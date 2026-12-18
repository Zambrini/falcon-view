#pragma once
#include "base.hpp"
constexpr float durationSeconds=37.f;
constexpr int gullCount=7;
inline float channel(float z) {
    return 30*(1-cosf(max(z,0.f)*.0112f))+6.5f*sinf(z*.015f)-56*smooth(225,475,z)
        +100*smooth(660,1180,z)-55*smooth(-50,-385,z)+28*smooth(-90,-190,z);
}
inline float breadth(float z) {
    return 21.4f + 10.0f*gauss(z/109)+4.8f*gauss((z+201)/54)
        - 3.0f*gauss((z-175)/66)-9.2f*band(352,520,650,837,z)
        +2.6f*sinf(.034f*z)+1.4f*sinf(.051f*z+2.2f)+166*smooth(735,1060,z);
}
struct Gull {
    V pos,dir;
    float flap,bank,size;
};
inline Gull bird(float t,int i){
    const float dzs[]={0,7,-5.2f,-1,10.6f,3.5f,-9};
    const float dxs[]={0,-6.6f,4.5f,-8,4.7f,8.2f,-2.6f};
    float f=float(i);
    float side=(i==0||i==2||i==1||i==6)?-1:1;
    auto pos=[&](float a){
        float z=-197.0f+(a-7.8f)*18.7f+dzs[i]+2.8f*sinf((a-7.0f)*.49f+f*4.2f)+.23f*(a-8)*cosf(2*f);
        float panic=i==0?smooth5(21.216f,22.52f,a):smooth5(20.2f+.14f*cosf(5*f),22.35f+.16f*sinf(3*f),a);
        float x=channel(z)+dxs[i]+2.3f*sinf(.72f*a+f*3.7f)+side*panic*(19+3.0f*sinf(f*3.3f));
        float y=4.1f+1.1f*sinf(a*1.64f+f*2.6f)+.72f*cosf(a*.4f+f)+panic*(12+f*1.2f);
        if(i==0)y-=1.32f*band(19.9f,20.9f,21.28f,21.85f,a);
        return v(x,y,z);
    };
    float phase=2*PI*(3.25f*t+.12f*sinf(2*t+f)+f*3.34f+1.7f*smooth(20.1f,22.1f,t));
    float flap=(.15f+.85f*smooth(-.8f,.1f,sinf(t*2.3f+f*1.7f)))*sinf(phase);
    return {pos(t),norm(pos(t+.012f)-pos(t-.012f)),flap, .17f*sinf(1.7f*t+3*f)+side*.95f*band(20.0f,21.3f,21.68f,22.6f,t), 1.17f+.12f*cosf(8*f)};
}
inline float diveAngle(float t) {
    return .09f+1.225f*smooth(0,2.4f,t)-1.315f*smooth(9.35f,12,t);
}
inline float diveSpeed(float t){return 38+8.3f*t-.174f*t*t;}
inline V freeFall(float t) {
    double y=0,z=0;
    for(int i=0;i<240;i++){
        float q=lerp(t,12,(i+.5f)/240);float a=diveAngle(q),vel=diveSpeed(q);
        y+=sinf(a)*vel;z-=cosf(a)*vel;
    }
    return v(0,1.65f+float(y*(12-t)/240),float(z*(12-t)/240));
}
inline V pathPoint(float t){
    if(t<9) {
        V end=freeFall(0);
        float tau=t-9, omega=.168f, R=38/omega;
        return end+v(R*(cosf(omega*tau)-1),-3.42f*tau+8.6f*(1-cosf(.75f*tau)),R*sinf(omega*tau));
    }
    if(t<21){
        V p=freeFall(t-9);
        p.x=-10.f*smooth(9,16,t)*smooth(21,18,t);
        return p;
    }
    float u=t-21, z=40*u+290*(1-expf(-.25f*u));
    float k=max(0.f,t-28.6f);
    z-=k*k*(2.96f-.163f*k)*smooth(0,2,k);
    float a=smooth(20.93f,21.57f,t);
    float x=channel(z)*a+a*(2.4f*sinf(u*2.9f)+2.1f*sinf(u*1.7f)-2.5f*cosf(u*.87f))*smooth(590,390,z);
    x+=6.5f*gauss((z-472)/38)-3.1f*gauss((z-571)/48)+15*smooth(30,35,t);
    float y=1.65f+a*(-.35f+.31f*sinf(u*2.46f)+.17f*sinf(u*3.97f))
        +1.65f*gauss((z-290)/47)+.87f*gauss((z-473)/38)
        +k*k*(9.28f-.842f*k);
    return v(x,y,z);
}
inline V position(float t){
    if(t>35){
        V end=pathPoint(35),velocity=(end-pathPoint(34.993f))/.007f;
        float u=t-35;
        return end+velocity*u+v(-.3f,-3.87f,.72f)*u*u;
    }
    // Smooth the bank into the first bend. Filtering only the lateral component
    // preserves the pull-out curve and the height above each wave.
    V p=pathPoint(t);
    if(t>19.5f&&t<30){
        float lateral=0,weight=0;
        for(int i=-18;i<=18;i++){
            float dt=float(i)*.034f;
            float w=gauss(dt/.265f);
            lateral+=w*pathPoint(t+dt).x;
            weight+=w;
        }
        p.x=lerp(p.x,lateral/weight,band(19.5f,20.24f,28.94f,30,t));
    }
    p.y+=.41f*gauss((t-25.864f)/.264f);
    return p;
}
struct Sight {
    V p,r,u,f;
    float lens,bank,fold;
};
inline Sight gaze(float t) {
    V p=position(t);
    V d=norm(position(t+.26f)-position(t-.1f));
    float yaw=atan2f(d.x,d.z),pit=asinf(clamp(d.y,-1,1));
    float bank=-.213f-.104f*sinf(t*.867f);
    float hfov=86;
    float signal=smooth5(5.15f,6.93f,t)*smooth5(11.4f,8.74f,t);
    if(t<12){
        yaw+=(.116f-.011f*t)*smooth(6,3,t);
        pit=lerp(-.015f-.043f*sinf(t*.73f),pit,smooth(3.8f,6.4f,t));
        V prey=norm(bird(t,0).pos-p);
        yaw=lerp(yaw,atan2f(prey.x,prey.z),signal);
        pit=lerp(pit,asinf(prey.y),signal);
        pit=lerp(pit,rad*(-71.25f-8.8f*smooth(9.09f,11.31f,t)),smooth(8.56f,9.29f,t)*smooth(12,11.3f,t));
        bank=lerp(bank,-.037f,signal);
        hfov*=expf(-2.88f*smooth5(6.21f,7.53f,t)*smooth5(10.00f,8.62f,t));
    }
    float rush=band(9,13,19.6f,22,t);
    hfov+=16*rush+6*band(20.1f,21.8f,29,32,t);
    bank*=smooth(10,8,t);
    bank+=1.12f*gauss((t-10.82f)/1.22f)-.5f*gauss((t-13.8f)/1.65f)+.38f*gauss((t-16.5f)/1.32f)-.24f*gauss((t-19.1f)/1.42f);
    if(t>=11){
        pit+=.085f*band(12.8f,14.7f,17,18.7f,t)-.065f*band(11.33f,12,12.7f,14,t);
        pit+=.09f*band(18.2f,19.7f,20.0f,20.92f,t);
        pit+=.04f*band(20.7f,21,28.53f,29.1f,t);
        pit=lerp(pit,.101f+.035f*sinf(.86f*t),smooth5(31.08f,34.76f,t));
        yaw-=.175f*smooth(31.62f,35.4f,t);
        pit-=.157f*smooth5(33.92f,37.47f,t);
        hfov+=6.f*smooth5(31.37f,36.75f,t);
        bank+=.116f*smooth(34.4f,37.45f,t);
        V ahead=norm(position(t+.94f)-position(t+.42f));
        V before=norm(position(t-.05f)-position(t-.52f));
        bank+=clamp((ahead.x-before.x)*.92f,-.59f,.59f)*smooth(20.3f,21.15f,t);
        bank+=.34f*gauss((t-30)/1.18f)-.32f*gauss((t-33.55f)/1.72f);
    }
    float shake=(1-.88f*signal)*(.0023f+.0034f*rush+.00176f*band(19,21,28,30,t));
    yaw+=shake*fbm(t*1.7f,77,3);
    pit+=shake*fbm(t*2.37f,234,3);
    bank+=1.86f*shake*fbm(t*1.93f,17,3);
    V f=v(sinf(yaw)*cosf(pit),sinf(pit),cosf(yaw)*cosf(pit));
    V r=v(cosf(yaw),0,-sinf(yaw));
    V u=cross(f,r);
    float fold=band(8.67f,9.62f,18.83f,20.15f,t);
    return {p,cosf(bank)*r-sinf(bank)*u,cosf(bank)*u+sinf(bank)*r,f,tanf(.5f*rad*hfov),bank,fold};
}
