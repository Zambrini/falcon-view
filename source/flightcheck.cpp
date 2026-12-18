#include "avian.hpp"
// Print motion and pose controls for the stereo mix, one sample per frame.
int main(){
    printf("time,px,py,pz,fx,fy,fz,rx,ry,rz,roll,fov,prey_dist,bx,by,bz,wing_L,wing_R,flap,tuck\n");
    for(int i=-3;i<=int(durationSeconds*60)+3;i++){
        float t=i/60.f;
        auto a=gaze(t);float d=1e5f;
        for(int j=0;j<gullCount;j++)d=min(d,len(bird(t,j).pos-a.p));
        V b=bird(t,0).pos;
        avian::Wing L(t,-1),R(t,1);
        printf("%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f\n",
               t,a.p.x,a.p.y,a.p.z,a.f.x,a.f.y,a.f.z,a.r.x,a.r.y,a.r.z,a.bank/rad,2*atanf(a.lens)/rad,d,
               b.x,b.y,b.z,L.expose,R.expose,L.beat,L.tuck);
    }
}
