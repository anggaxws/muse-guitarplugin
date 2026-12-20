#include "Engine.hpp"
#include <cassert>
#include <cstdio>
int main() {
    for(int rate : {44100,48000}) {
        Engine e(rate);
        Settings s;
        float peak=0;
        for(int section=0;section<50;section++){
            s.v[Tight]=section%2?7:5;
            s.v[Gain]=section%2?5:6;
            for(int i=0;i<24*rate;i++){
                float y=e.tick(i%rate<rate/2?.07f*sinf(.015f*i):.0001f,s);
                assert(std::isfinite(y) && fabsf(y)<1);
                peak=std::max(peak,fabsf(y));
            }
        }
        printf("%d Hz 1200 seconds 50 sections peak %.4f\n",rate,peak);
    }
}
