#pragma once
#include <algorithm>
#include <cmath>
#include <vector>

// Order matches Control in Model.swift.
enum Parameter {
    Tight, Gain, Bass, Mids, Treble, Threshold, Echo, Reverb,
    Trim, Hum, Harmonics, Attack, Hold, Release, Reduction,
    Drive, Tone, Level, Amp, AmpGain, Cabinet, Presence, Edge, Fizz, Quality,
    DelayMs, Feedback, Space, Decay, Output, Bypass, Pitch, Oscillation, Count
};
struct Settings {
    int buzzMask=0;
    float v[Count]={7,5,5,7,5,-55,0,0,0,0,0,1,40,120,80,
                    1,5,0,3,5,1,5,5,8000,0,250,30,0,1,0,0};
};

// One second of muted input, analyzed only from the editor thread.
// Bits 0...9 and 10...19 select the first ten multiples of 50 and 60 Hz.
inline int buzzFrequency(int bit) { return (bit%10+1)*(bit<10?50:60); }

inline int detectBuzz(const float *samples,int rate) {
    double power=0;
    for(int i=0;i<rate;i++) power+=double(samples[i])*samples[i];
    power/=rate;
    int mask=0, weaker=0;
    for(int bit=0;bit<20;bit++) {
        if(bit==14) continue; // 300 Hz already covered by bit 5
        double c=2*cos(6.283185307179586*buzzFrequency(bit)/rate);
        double a=0,b=0;
        for(int i=0;i<rate;i++) {
            double t=samples[i]+c*a-b;
            b=a;
            a=t;
        }
        double line=2*(a*a+b*b-c*a*b)/(double(rate)*rate);
        if(line>std::max(1e-10,power*.006)) mask|=1<<bit;
        if(line>std::max(1e-10,power*.0006)) weaker|=1<<bit;
    }
    // A strong low mains line can hide quieter, more audible upper harmonics.
    // Only lower the detection floor within a confirmed mains family.
    if(mask & 7) mask |= weaker & 1023;
    if(mask & (7<<10)) mask |= weaker & ((1023<<10) | (1<<5));
    return mask;
}

struct Notch {
    // Double precision keeps the zeros centered at low frequencies at high sample rates.
    double x1=0,x2=0,y1=0,y2=0,c=0,r=0;
    float run(float x) {
        double y=x-c*x1+x2+r*(c*y1-r*y2);
        x2=x1; x1=x; y2=y1; y1=y;
        return float(y);
    }
};

struct Engine {
    float rate, envelope=0, open=0, low=0, body=0, mid=0, cab=0;
    float last=0, tone=0, bite=0, speaker=0, dc=0, peak=0, detector=0;
    int hold=0, cursor=0;
    Notch hum[20];
    int activeMask=0;
    std::vector<float> echo, room;
    explicit Engine(float r):rate(r),echo(int(r*2)),room(int(r*2)){
        for(int i=0;i<20;i++) {
            hum[i].c=2*cos(6.283185307179586*buzzFrequency(i)/rate);
            hum[i].r=exp(-12.0/rate);
        }
    }
    float filter(float &state,float x,float hz) {
        float a=6.283185f*hz/rate;
        return state+=(x-state)*a/(1+a);
    }
    static float db(float value) { return exp2f(value/6.0206f); }

    float history[8192]{}, phase=0, pitchMix=0;
    int write=0;
    float shift(float x,float semitones) {
        history[write]=x;
        int pos=write;
        write=(write+1)&8191;
        pitchMix=std::clamp(pitchMix+(semitones==0?-.005f:.005f),0.f,1.f);
        if(!pitchMix) { phase=0; return x; }
        // Two moving read heads, half a window apart. Fade out at the wrap.
        float window=.032f*rate;
        phase+=(1-exp2f(semitones/12))/window;
        phase-=floorf(phase);
        auto read=[&](float t) {
            float delay=t*window+2;
            int a=pos-int(delay);
            float f=delay-int(delay);
            return history[a&8191]*(1-f)+history[(a-1)&8191]*f;
        };
        float weight=1-fabsf(phase*2-1);
        float y=weight*read(phase)+(1-weight)*read(phase<.5f?phase+.5f:phase-.5f);
        return x+(y-x)*pitchMix;
    }

    float tick(float dry,const Settings &settings) {
        const auto &p=settings.v;
        float x=dry*db(p[Trim]);
        peak=fabsf(x);
        int mask=settings.buzzMask;
        if(p[Hum]) mask=(p[Harmonics]?7:1)<<(p[Hum]==1?0:10);
        if(mask!=activeMask) {
            for(int i=0;i<20;i++) if((mask^activeMask)&(1<<i))
                hum[i].x1=hum[i].x2=hum[i].y1=hum[i].y2=0;
            activeMask=mask;
        }
        for(unsigned bits=mask;bits;bits&=bits-1)
            x=hum[__builtin_ctz(bits)].run(x);
        detector=fabsf(x);
        envelope=std::max(detector,envelope*(1-50/rate));
        // Open on an attack, then allow 3 dB of decay before starting release.
        float threshold=db(p[Threshold]-(hold>0?3.f:0.f));
        if(envelope>threshold) hold=1+int(rate*.001f*p[Hold]);
        bool active=hold>0;
        if(active) --hold;
        float time=active?p[Attack]:p[Release]/3;
        open+=((active?1.f:0.f)-open)*1000/(time*rate);
        float floor=db(-p[Reduction]*.5f);
        float gate=floor+(1-floor)*open;
        x=shift(x*gate,p[Pitch]);
        // Bounded intro experiment after the detector. Never drives calibration.
        if(p[Drive]==2 && p[Oscillation]>0) {
            oscillator+=(110+33*p[Oscillation])/rate;
            oscillator-=floorf(oscillator);
            x+=.003f*p[Oscillation]*gate*sinf(6.283185f*oscillator);
        }
        if(p[Tight]>0) x-=filter(low,x,p[Tight]*16);
        if(p[Drive]) {
            float smooth=filter(tone,x,1300);
            x+=(x-smooth)*(p[Tone]-5)*.16f;
        }

        // Interpolate the input and average the nonlinear substeps before decimation.
        int n=p[Quality]?4:2;
        // High-gain boost before saturation compensates for quiet DI and low-string
        // attenuation. Keep clean and crunch voicing and the output ceiling unchanged.
        float driveGain=1;
        if(p[Drive]==1)
            driveGain=p[Amp]==3 ? db(10+4.5f*p[Gain]) : 2+p[Gain];
        if(p[Drive]==2) driveGain=db(17+4.5f*p[Gain]);
        float sum=0;
        for(int i=1;i<=n;++i) {
            float a=last+(x-last)*i/n;
            if(p[Drive]==1) a=tanhf(a*driveGain);
            if(p[Drive]==2) a=tanhf(a*driveGain+.32f)-.309507f;
            if(p[Drive]) a*=db(p[Level]);
            if(p[Amp]) {
                float gain=(.5f+p[AmpGain]*.1f)*(p[Amp]==1?1:p[Amp]==2?2:4);
                a=tanhf(a*gain);
                if(p[Amp]==3) a=tanhf(a*1.35f);
            }
            sum+=a;
        }
        last=x;
        x=sum/n;
        x-=filter(dc,x,15);
        if(p[Amp]) {
            float b=filter(body,x,240), m=filter(mid,x,2200);
            x=b*(p[Bass]*.15f+.25f)+(m-b)*(p[Mids]*.15f+.25f)+(x-m)*(p[Treble]*.15f+.25f);
            x+=(x-filter(bite,x,3200))*(p[Presence]-5)*.14f;
        }
        x+=(x-filter(speaker,x,1550))*(p[Edge]-5)*.14f;
        if(p[Cabinet]) x=filter(cab,x,p[Cabinet]==1?3700:5400);
        x=filter(fizz,x,p[Fizz])*gate*.4f;

        int size=int(echo.size());
        auto tap=[&](int samples){return (cursor+size-samples)%size;};
        float repeat=echo[tap(int(rate*p[DelayMs]*.001f))];
        echo[cursor]=x+repeat*p[Feedback]*.01f;
        x+=repeat*p[Echo]*.1f;
        float length=p[Space]?.037f:.061f;
        float wet=.5f*(room[tap(int(rate*length))]+room[tap(int(rate*length*.719f))]);
        room[cursor]=x+wet*db(-60*length/p[Decay]);
        cursor=(cursor+1)%size;
        x+=wet*p[Reverb]*.1f;
        return tanhf(x*db(p[Output]));
    }
    float fizz=0, oscillator=0;
};
