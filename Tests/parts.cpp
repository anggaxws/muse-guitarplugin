#include "Engine.hpp"
#include <cassert>
#include <cstdio>
int main(){
    Settings s;
    s.v[Echo]=5;
    s.v[DelayMs]=250;
    Engine e(48000);
    float tail=0;
    for(int i=0;i<24000;i++){
        float y=e.tick(i<2000?.1f*sinf(.1f*i):0,s);
        if(i>12000) tail+=y*y;
    }
    assert(tail>1);
    puts("Echo survives closed gate");
}
