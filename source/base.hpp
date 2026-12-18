#pragma once
#include <simd/simd.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <vector>
#include <string>
#include <cassert>
#include <dispatch/dispatch.h>
#include <chrono>
using std::min;
using std::max;
using std::vector;
using std::string;
using V = simd_float3;
using V2 = simd_float2;
using V4 = simd_float4;
constexpr float PI = 3.14159265358979323846f;
constexpr float rad = PI/180;
inline V v(float x, float y, float z){ return V{x,y,z}; }
inline V4 row(V p,float w){return V4{p.x,p.y,p.z,w};}
inline float dot(V a,V b){return simd_dot(a,b);}
inline V cross(V a,V b){return simd_cross(a,b);}
inline float len(V a){return simd_length(a);}
inline V norm(V a){return simd_normalize(a);}
inline float sq(float x){return x*x;}
inline float clamp(float x, float a=0, float b=1){ return max(a,min(x,b)); }
inline float lerp(float a,float b,float f){return a+(b-a)*f;}
inline V lerp(V a,V b,float f){return a+(b-a)*f;}
inline float smooth(float a,float b,float x){float f=clamp((x-a)/(b-a)); return f*f*(3-2*f);}
inline float smooth5(float a,float b,float x){float f=clamp((x-a)/(b-a));return f*f*f*(10+f*(6*f-15));}
inline float gauss(float x){return expf(-x*x);}
inline float band(float a,float b,float c,float d,float x){return smooth(a,b,x)*smooth(d,c,x);}
inline float smax(float a,float b,float k){float t=max(k-fabsf(a-b),0.f); return max(a,b)+t*t*(.25f/k);}
inline float smin(float a,float b,float k){return -smax(-a,-b,k);}
inline float fract(float a){return a-floorf(a);}
inline uint32_t hash32(uint32_t x){x^=x>>16;x*=0x7feb352du;x^=x>>15;x*=0x846ca68bu;x^=x>>16;return x;}
inline float h01(uint32_t x){return float(hash32(x)>>8)*0x1p-24f;}
struct RNG {
    uint32_t state;
    RNG(uint32_t a):state(a){}
    float r(){state+=0x9e3779b9u;return h01(state);}
    float u(float a,float b){return lerp(a,b,r());}
    float s(){return 2*r()-1;}
    float bell(){return (s()+s()+s());}
    int i(int n){return min(n-1,int(n*r()));}
    V ball(){V d; do{d=v(s(),s(),s());}while(dot(d,d)>1);return d;}
};
// Simplex gradient noise, using a fixed integer lattice hash.
inline float simplex(float x,float y) {
    const float F=.36602540378f,G=.211324865405f;
    float t=(x+y)*F; int i=int(floorf(x+t)),j=int(floorf(y+t));
    t=float(i+j)*G;
    float X=x-(float(i)-t),Y=y-(float(j)-t);
    int m=X>Y, n=1-m;
    auto corner=[](float a,float b,int i,int j) {
        float q=max(0.f,.5f-a*a-b*b);q*=q;
        uint32_t z=hash32(uint32_t(i)*0xc7a2549du+uint32_t(j)*0x312db3b7u);
        float f=(z&1)?a:b,g=(z&1)?b:a;
        return q*q*(((z&2)?f:-f)+((z&4)?g:-g)*.41421356f);
    };
    return 92.f*(corner(X,Y,i,j)+corner(X-float(m)+G,Y-float(n)+G,i+m,j+n)+corner(X-1+2*G,Y-1+2*G,i+1,j+1));
}
inline float fbm(float x,float z,int n,float gain=.48f) {
    float sum=0,a=1;
    for(int k=0;k<n;k++){sum+=simplex(x,z)*a;float ox=x;x=1.741f*x-1.082f*z+7.2f;z=1.082f*ox+1.741f*z-4.9f;a*=gain;}
    return sum;
}
inline double now(){
    using namespace std::chrono;
    return duration<double>(steady_clock::now().time_since_epoch()).count();
}
template<class F> void parallel(int n,const F& f) {
    dispatch_apply(size_t(n),dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^(size_t i){f(int(i));});
}
struct F3 {
    float x,y,z;
    F3()=default;
    F3(V a):x(a.x),y(a.y),z(a.z){}
    operator V() const{return v(x,y,z);}
};
struct Vertex {
    F3 p;
    uint32_t tint;
    F3 n;
    uint32_t kind;
};
struct Face {uint32_t a,b,c;};
inline uint32_t rgb(float r,float g,float b,float a=1){
    auto u=[](float x){return (uint32_t)(clamp(x)*255+.5f);};
    return u(r)|(u(g)<<8)|(u(b)<<16)|(u(a)<<24);
}
inline uint32_t rgb(V c,float a=1){return rgb(c.x,c.y,c.z,a);}
struct Mesh {
    vector<Vertex> pt;
    vector<Face> tri;
    uint32_t add(V p,V n, uint32_t color=~0u, uint32_t kind=0){
        pt.push_back({p,color,n,kind});return (uint32_t)pt.size()-1;
    }
    void face(uint32_t a,uint32_t b,uint32_t c){tri.push_back({a,b,c});}
    void quad(uint32_t a,uint32_t b,uint32_t c,uint32_t d){face(a,b,c);face(c,d,a);}
    void flat(V a,V b,V c,V normal,uint32_t color,uint32_t kind){
        uint32_t i=add(a,normal,color,kind);add(b,normal,color,kind);add(c,normal,color,kind);face(i,i+1,i+2);
    }
};
struct Placed {
    V x,y,z,t;
    unsigned mesh;
    uint32_t tint;
    unsigned mask;
};
struct World {
    vector<Mesh> meshes;
    vector<Placed> obj;
    int addMesh(Mesh&& m){
        int id=(int)meshes.size(); meshes.emplace_back(std::move(m));return id;
    }
    int place(int id,V pos=v(0,0,0),V scale=v(1,1,1),float angle=0,uint32_t tint=~0u,unsigned mask=255){
        float c=cosf(angle),s=sinf(angle);
        obj.push_back({scale.x*v(c,0,-s),v(0,scale.y,0),scale.z*v(s,0,c),pos,(unsigned)id,tint,mask});
        return int(obj.size()-1);
    }
};
