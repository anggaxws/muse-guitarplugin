#import "Bridge.h"
#include "Engine.hpp"
#include <atomic>
#include <memory>

struct Processor {
    std::atomic<float> values[Count]{}, meters[4]{};
    std::atomic<unsigned> revision{0};
    std::atomic<int> buzzMask{0};
    // Editor requests a fresh capture. Only the render thread writes samples.
    // Once ready, the buffer stays immutable until the next editor request.
    std::atomic<unsigned> request{0}, ready{0};
    unsigned capture=0;
    int position=0, captureRate=0, captureChannels=0;
    float idle[2][192000]{};
    unsigned applied=0;
    Settings current, target;
    std::atomic<bool> muted{false};
    float volume=1;
    float switchMix=0;
    bool switching=false;
    int ramp=0, channels=0, capacity=0;
    std::unique_ptr<Engine> engines[2];
    std::vector<float> scratch;

    // One bounded attempt per buffer. Retain the previous target during a write.
    void update() {
        unsigned stamp=revision.load();
        if(switching || stamp==applied || stamp%2) return;
        Settings next;
        for(int i=0;i<Count;i++) next.v[i]=values[i].load();
        next.buzzMask=buzzMask.load();
        if(stamp!=revision.load()) return;
        target=next;
        if(!applied) current=target;
        switching |= current.buzzMask!=target.buzzMask;
        for(int i : {Hum,Harmonics,Drive,Amp,Cabinet,Quality,Space})
            switching |= current.v[i]!=target.v[i];
        applied=stamp;
        ramp=256;
    }
    void advance() {
        if(!ramp) return;
        // Briefly crossfade through dry while switching discrete processing modes.
        if(ramp==128) current.buzzMask=target.buzzMask;
        if(switching) {
            switchMix=1-fabsf(float(ramp-128)/128);
            if(ramp==1) { switching=false; switchMix=0; }
        }
        for(int i=0;i<Count;i++) {
            float &value=current.v[i];
            switch(i) {
                case Hum: case Harmonics: case Drive: case Amp: case Cabinet: case Quality: case Space:
                    if(ramp==128) value=target.v[i];
                    break;
                default: value+=(target.v[i]-value)/ramp;
            }
        }
        --ramp;
    }
};
static_assert(std::atomic<float>::is_always_lock_free);
Processor *createProcessor(){return new Processor;}
void destroyProcessor(Processor *p){delete p;}
void prepare(Processor *p,double rate,int channels,int frames){
    // Discard any partial capture when the host reconfigures its buses.
    p->position=p->captureRate;
    p->channels=channels;
    p->capacity=frames;
    p->scratch.resize(channels*frames);
    for(int i=0;i<channels;i++) p->engines[i]=std::make_unique<Engine>(rate);
    p->applied=0;
}
void beginBuzzCapture(Processor *p){ ++p->request; }
int readBuzzMask(Processor *p){
    unsigned done=p->ready.load();
    if(!done || done!=p->request.load()) return -1;
    int mask=0;
    for(int c=0;c<p->captureChannels;c++)
        mask |= detectBuzz(p->idle[c],p->captureRate);
    return mask;
}
void publish(Processor *p,const float *values,int count,int mask){
    if(count!=Count) return;
    ++p->revision;
    p->buzzMask=mask & 0xfffff;
    for(int i=0;i<Count;i++) p->values[i]=values[i];
    ++p->revision;
}
void muteOutput(Processor *p,int mute){p->muted.store(mute!=0);}
float detectorPeak(Processor *p){return p->meters[3].exchange(0);}
float meter(Processor *p,int index){return p->meters[index].exchange(0);}
AUInternalRenderBlock renderer(Processor *p){
    return ^AUAudioUnitStatus(AudioUnitRenderActionFlags *flags,const AudioTimeStamp *time,
        AUAudioFrameCount frames,NSInteger bus,AudioBufferList *out,const AURenderEvent *,
        AURenderPullInputBlock pull) {
        if(!pull || bus || out->mNumberBuffers!=p->channels || frames>p->capacity)
            return kAudioUnitErr_InvalidParameter;
        for(int c=0;c<p->channels;c++){
            auto &b=out->mBuffers[c];
            if(!b.mData) b.mData=p->scratch.data()+c*p->capacity;
            b.mDataByteSize=frames*sizeof(float);
        }
        auto status=pull(flags,time,frames,0,out);
        if(status) return status;
        bool silent=*flags & kAudioUnitRenderAction_OutputIsSilence;
        *flags &= ~kAudioUnitRenderAction_OutputIsSilence;
        unsigned request=p->request.load();
        if(request!=p->capture) {
            p->capture=request;
            p->position=0;
            p->captureChannels=p->channels;
            p->captureRate=int(p->engines[0]->rate);
        }
        if(p->position<p->captureRate) {
            int n=std::min(int(frames),p->captureRate-p->position);
            for(int c=0;c<p->captureChannels;c++) {
                float *dest=p->idle[c]+p->position;
                if(silent) std::fill_n(dest,n,0.f);
                else std::copy_n(static_cast<float*>(out->mBuffers[c].mData),n,dest);
            }
            p->position+=n;
            if(p->position==p->captureRate) p->ready.store(p->capture);
        }
        p->update();
        float peaks[4]={};
        float step=p->muted.load() ? -1.f/128 : 1.f/128;
        for(unsigned i=0;i<frames;i++) {
            p->advance();
            p->volume=std::clamp(p->volume+step,0.f,1.f);
            for(int c=0;c<p->channels;c++){
                auto &e=*p->engines[c];
                float &sample=static_cast<float*>(out->mBuffers[c].mData)[i];
                float dry=silent?0:sample;
                float wet=e.tick(dry,p->current);
                sample=wet+(dry-wet)*std::max(p->switchMix,p->current.v[Bypass]);
                sample*=p->volume;
                peaks[3]=std::max(peaks[3],e.detector);
                peaks[0]=std::max(peaks[0],std::max(e.peak,fabsf(dry)));
                peaks[1]=std::max(peaks[1],fabsf(sample));
                peaks[2]=std::max(peaks[2],e.open);
            }
        }
        for(int i=0;i<4;i++) if(peaks[i]>p->meters[i].load()) p->meters[i]=peaks[i];
        return noErr;
    };
}

// Offline approximation for A/B. Never called by the render block.
float referenceLevel(const float *values,int count) {
    if(count!=Count) return 0;
    Settings s;
    std::copy_n(values,Count,s.v);
    s.v[Reduction]=0;
    Engine engine(48000);
    float power=0;
    for(int i=0;i<8192;i++) {
        float x=.07f*sinf(.011f*i)+.03f*sinf(.033f*i)+.01f*sinf(.23f*i);
        float y=engine.tick(x,s);
        if(i>=4096) power+=y*y;
    }
    return 10*log10f(power/4096+1e-10f);
}
