#include "Engine.hpp"
#include <cassert>
#include <chrono>
#include <cstdio>

int main() {
    for(int rate : {44100,48000}) for(int quality : {0,1}) {
        Engine e(rate);
        Settings s;
        s.v[Quality]=quality;
        s.v[Reduction]=0;
        int impulse=-1;
        float largest=0;
        for(int i=0;i<rate/10;i++){
            float y=fabsf(e.tick(i==0?.1f:0,s));
            if(y>largest){largest=y; impulse=i;}
        }
        assert(impulse>=0 && impulse<=rate*.002);
        auto start=std::chrono::steady_clock::now();
        double power=0;
        for(int i=0;i<rate*5;i++){
            float y=e.tick(.08f*sinf(i*.07f),s);
            power+=y*y;
        }
        auto elapsed=std::chrono::duration<double>(std::chrono::steady_clock::now()-start).count();
        printf("%d Hz %dx impulse peak %d samples, %.2f ms per second, %.2f dB RMS\n",
            rate,quality?4:2,impulse,elapsed*200,10*log10(power/(rate*5)));
    }
}
