#include "flight.hpp"
int main(){
    for(int i=0;i<=2*durationSeconds;i++){
        float t=i*.5;
        auto a=gaze(t);
        V p=a.p,b=bird(t,0).pos;
        float speed=len(position(t+.01)-position(t-.01))*50;
        printf("%5.1f  %5.1f %5.1f %6.1f   %5.1f° %5.1f° %5.1f° %5.1f° %5.1fm/s    %4.0f %4.0f   %4.1f %4.1f\n",t,p.x,p.y,p.z,atan2f(a.f.x,a.f.z)/rad,asinf(a.f.y)/rad,a.bank/rad,2*atanf(a.lens)/rad,speed,b.x,b.z,channel(p.z),breadth(p.z));
    }
}
