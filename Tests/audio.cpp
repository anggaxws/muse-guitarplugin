#include "Engine.hpp"
#include <cassert>
#include <cstdio>
void testSustain();
int main() {
    testSustain();
    for (int rate : {44100,48000}) {
        Engine e(rate);
        Settings s;
        float energy=0, idle=0;
        for(int i=0;i<rate*4;i++){
            float x=i<rate*3 ? .08f*sin(690.*i/rate) : .0005f;
            float y=e.tick(x,s);
            assert(std::isfinite(y) && fabs(y)<1);
            if(i>rate*2 && i<rate*3) energy+=y*y;
            if(i>rate*3.9) idle+=y*y;
        }
        assert(energy>rate*.001 && idle<1e-6);
    }
    puts("Sustain and quiet pauses passed at both rates");
}

// A soft sustained note can fall 2 dB below the opening level after its attack.
void testSustain() {
    Engine e(48000);
    Settings s;
    s.v[Threshold]=-45;
    double tail=0;
    for(int i=0;i<96000;i++){
        float amp=i<12000?.01f:.0045f;
        float y=e.tick(amp*sinf(.0144f*i),s);
        if(i>=48000) tail+=y*y;
    }
    assert(tail>48);
    puts("Soft sustain survives near the gate threshold");
}
