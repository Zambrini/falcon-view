#include "flight.hpp"
int main(){
    for(int j=0;j<20;j++){
        float t=20+j*.1;
        auto eye=gaze(t);
        printf("%.2f | ",t);
        for(int i=0;i<7;i++){
            auto b=bird(t,i);
            V d=b.pos-eye.p;
            float z=dot(eye.f,d);
            printf("%3.0f @%4.2f,%4.2f  ",z,dot(d,eye.r)/(eye.lens*z),dot(d,eye.u)/(eye.lens*z)*1.78f);
        }
        printf("\n");
    }
}
