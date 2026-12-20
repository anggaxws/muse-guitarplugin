#include "Engine.hpp"
#include <cassert>
#include <cstdio>

int main() {
    for(int rate : {44100,48000,96000}) for(int base : {50,60}) {
        std::vector<float> idle(rate);
        for(int i=0;i<rate;i++) {
            double phase=6.283185307179586*base*i/rate;
            idle[i]=.005*sin(phase)+.003*sin(2*phase)+.002*sin(7*phase)+.00025*sin(9*phase);
        }
        int profile=detectBuzz(idle.data(),rate);
        assert(profile==(base==50?323:323<<10));
        Settings s;
        s.buzzMask=profile;
        s.v[Reduction]=0; // keep the gate open to isolate filtering
        Engine filtered(rate), raw(rate);
        double wet=0,dry=0,note=0;
        for(int i=0;i<rate*2;i++) {
            float x=idle[i%rate];
            float y=filtered.tick(x+(i>=rate?.006f*sin(515.22*i/rate):0),s);
            if(i>=rate*1.5) note+=y*y;
            if(i>rate*.5 && i<rate) {
                wet+=y*y;
                float z=raw.tick(x,Settings{}); dry+=z*z;
            }
        }
        printf("%d Hz, %d Hz buzz change %.1f dB\n",rate,base,10*log10(wet/dry));
        assert(wet<dry*.001 && note>rate*.001);
        std::fill(idle.begin(),idle.end(),0);
        assert(detectBuzz(idle.data(),rate)==0);
    }
}
