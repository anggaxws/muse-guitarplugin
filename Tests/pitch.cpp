#include "Engine.hpp"
#include <cassert>
#include <cstdio>
int main() {
    for(float shift : {-12.f,0.f,12.f}) {
        Engine e(48000);
        Settings s;
        s.v[Pitch]=shift;
        s.v[Drive]=s.v[Amp]=s.v[Cabinet]=s.v[Reduction]=s.v[Tight]=0;
        int crossings=0, onset=-1;
        float last=0;
        for(int i=0;i<4800;i++) e.tick(0,s);
        for(int i=0;i<96000;i++){
            float y=e.tick(.2f*sinf(i*(6.283185f*250/48000)),s);
            if(onset<0 && fabsf(y)>.001f) onset=i;
            if(i>=48000 && y>=0 && last<0) crossings++;
            last=y;
        }
        printf("%+.0f st: %d Hz, onset %.2f ms\n",shift,crossings,onset/48.f);
        assert(std::abs(crossings-250*exp2f(shift/12))<4);
        assert(onset>=0 && onset<(shift==0?4:2000));
    }
}
