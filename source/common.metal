#include <metal_stdlib>
#include <metal_raytracing>
using namespace metal;
using namespace raytracing;
constant float PI=3.141592653589793f;
constant float3 up=float3(0,1,0);
constant float3 white=float3(1);
constant float3 soot=float3(0);
constant float3 Y=float3(.2126,.7152,.0722);
struct Vertex { packed_float3 p;uint tint;packed_float3 n;uint kind; };
struct Face {uint a,b,c;};
struct Instance { float4 x,y,z;uint4 offsets; };
struct View {float4 p,r,u,f;};
struct Params {
    View a,b;
    uint4 dim,mode;
    float4 light,misc;
};
typedef instance_acceleration_structure Scene;
typedef texture2d<float> Field;
typedef texture3d<float> Cloud;
typedef intersection_result<triangle_data,instancing> Hit;
struct Data {
    device const Vertex* pts;
    device const Face* tri;
    device const Instance* obj;
};
struct Surface {
    float3 p,n,gn;
    float4 tint;
    uint kind;
};
inline float sq(float a){return a*a;}
inline float p5(float a){float b=a*a;return b*b*a;}
inline float sstep(float a,float b,float x){float f=saturate((x-a)/(b-a));return f*f*(3-2*f);}
inline float window(float a,float b,float c,float d,float x){return sstep(a,b,x)*sstep(d,c,x);}
inline float lum(float3 a){return dot(a,Y);}
inline float3 mulCol(float3 color,float sat){return mix(float3(lum(color)),color,sat);}
inline uint ihash(uint x){x^=x>>16;x*=0x7feb352du;x^=x>>15;x*=0x846ca68bu;x^=x>>16;return x;}
inline float rnd(uint a){return float(ihash(a)>>8)*0x1p-24f;}
inline float2 rand2(uint a){return float2(rnd(a),rnd(a+0x49281u));}
inline float3 rand3(uint a){return float3(rnd(a),rnd(a+0x49281u),rnd(a+0xa873c3bu));}
inline uint lattice(int2 i,int n){uint2 u=uint2(i)&uint(n-1);return u.x+u.y*739159u;}
inline uint lattice(int3 i,int n){uint3 u=uint3(i)&uint(n-1);return u.x+u.y*739159u+u.z*1904839u;}
inline float4 color(uint a){return float4(as_type<uchar4>(a))*(1.f/255.f);}
inline float2 rot(float2 a,float c=.8f,float s=.6f){return float2(c*a.x-s*a.y,s*a.x+c*a.y);}
inline float2 polar(float a){return float2(cos(a),sin(a));}
inline float gradNoise(float2 p,int n,uint seed){
    int2 i=int2(floor(p));
    float2 f=fract(p),w=f*f*f*(10+f*(6*f-15));
    float a=dot(f,polar(2*PI*rnd(seed+lattice(i,n))));
    float b=dot(f-float2(1,0),polar(2*PI*rnd(seed+lattice(i+int2(1,0),n))));
    float c=dot(f-float2(0,1),polar(2*PI*rnd(seed+lattice(i+int2(0,1),n))));
    float d=dot(f-1,polar(2*PI*rnd(seed+lattice(i+1,n))));
    return 1.68f*mix(mix(a,b,w.x),mix(c,d,w.x),w.y);
}
inline float2 cracks(float2 p,int n){
    int2 i=int2(floor(p));float2 f=fract(p);
    float a=10,b=10;
    for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
        int2 j=int2(x,y);
        float2 d=float2(j)+rand2(lattice(i+j,n))-f;
        float k=dot(d,d);
        b=min(b,max(k,a));a=min(a,k);
    }
    return float2(sqrt(a),sqrt(b)-sqrt(a));
}
kernel void makeNoise(texture2d<float,access::write> tex [[texture(0)]],uint2 id[[thread_position_in_grid]]) {
    float2 uv=float2(id)/float(tex.get_width());
    float base=gradNoise(uv*256,256,324u);
    float a=0,b=0,g=.5f;
    for(int i=0;i<6;i++){
        float t=gradNoise(uv*float(32<<i),32<<i,57284u+uint(i)*912u);
        a+=t*g;b+=abs(t)*g;g*=.56f;
    }
    float2 cell=cracks(uv*100.f*(1.28f),128);
    tex.write(saturate(float4(.5f+.49f*base,.5f+.68f*a,1.12f*b,cell.y)),id);
}
inline float noise3(float3 p,int n){
    int3 i=int3(floor(p));float3 f=fract(p);
    f=f*f*(3-2*f);
    float4 w=float4(1-f.x,f.x,1-f.x,f.x)*float4(1-f.y,1-f.y,f.y,f.y);
    float2 r;
    for(int z=0;z<2;z++){
        int3 m=i+int3(0,0,z);
        r[z]=dot(w,float4(rnd(lattice(m,n)),rnd(lattice(m+int3(1,0,0),n)),rnd(lattice(m+int3(0,1,0),n)),rnd(lattice(m+int3(1,1,0),n))));
    }
    return mix(r.x,r.y,f.z);
}
inline float cells3(float3 p,int n){
    int3 i=int3(floor(p));float3 f=fract(p);
    float a=10;
    for(int z=-1;z<=1;z++)for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
        int3 m=int3(x,y,z);
        float3 d=float3(m)+rand3(lattice(i+m,n))-f;
        a=min(a,dot(d,d));
    }
    return 1-saturate(sqrt(a)*.965f);
}
kernel void makeVolume(texture3d<float,access::write> tex [[texture(0)]],uint3 id[[thread_position_in_grid]]){
    float3 uv=float3(id)/float(tex.get_width());
    float a=.57f*noise3(uv*8,8)+.26f*noise3(uv*16,16)+.12f*noise3(uv*32,32)+.05f*noise3(uv*64,64);
    float b=cells3(uv*5*1.6f,8);
    float c=cells3(uv*16,16);
    float d=cells3(uv*32,32);
    tex.write(float4(a,b,c,d),id);
}
constexpr sampler repeatLinear(coord::normalized,filter::linear,address::repeat);
inline float4 field(Field f,float2 p){return f.sample(repeatLinear,p/32.f);}
inline float noise(Field f,float2 p){return 2*f.sample(repeatLinear,p/256.f).r-1;}
inline float fBm(Field f,float2 p){return 2*field(f,p).g-1;}
inline float4 cloudTex(Cloud c,float3 p){return c.sample(repeatLinear,p);}
inline float2 projectRock(float3 p){return float2(p.x+.719f*p.z,p.y+.29f*p.z-.143f*p.x);}
inline float3 hemi(float3 n,float2 rand){
    float3 x=normalize(cross(n,(abs(n.y)<.91f?up:float3(0,0,1)))),y=cross(n,x);
    float2 sc=polar(2*PI*rand.x)*sqrt(rand.y);
    return x*sc.x+y*sc.y+n*sqrt(1-rand.y);
}
inline Hit intersectWorld(Scene scene,float3 o,float3 d,float tmin,float tmax,uint mask=255) {
    intersector<triangle_data,instancing> trace;
    trace.assume_geometry_type(geometry_type::triangle);
    trace.force_opacity(forced_opacity::opaque);
    return trace.intersect(ray(o,d,tmin,tmax),scene,mask);
}
inline bool occluded(Scene scene,float3 o,float3 d,float tmin,float tmax,uint mask=255) {
    intersector<triangle_data,instancing> trace;
    trace.assume_geometry_type(geometry_type::triangle);
    trace.force_opacity(forced_opacity::opaque);
    trace.accept_any_intersection(true);
    return trace.intersect(ray(o,d,tmin,tmax),scene,mask).type!=intersection_type::none;
}
inline Surface getSurface(Data data,Hit hit,float3 p,float3 rd){
    Instance o=data.obj[hit.instance_id];
    Face face=data.tri[hit.primitive_id+o.offsets.y];
    device const Vertex* v=data.pts+o.offsets.x;
    Vertex a=v[face.a],b=v[face.b],c=v[face.c];
    float2 uv=hit.triangle_barycentric_coord;
    float3 w=float3(1-uv.x-uv.y,uv);
    float3 n=w.x*float3(a.n)+w.y*float3(b.n)+w.z*float3(c.n);
    float3 gn=cross(float3(b.p)-float3(a.p),float3(c.p)-float3(a.p));
    gn=normalize(o.x.xyz*gn.x+o.y.xyz*gn.y+o.z.xyz*gn.z);
    n=normalize(o.x.xyz*n.x+o.y.xyz*n.y+o.z.xyz*n.z);
    if(dot(gn,rd)>0)gn=-gn;
    if(dot(n,gn)<0)n=-n;
    float4 tint=(w.x*color(a.tint)+w.y*color(b.tint)+w.z*color(c.tint))*color(o.offsets.z);
    return {p,n,gn,tint,a.kind};
}
