kernel void pathTrace(Scene scene [[buffer(0)]],
    device const Vertex* verts [[buffer(1)]],device const Face* inds [[buffer(2)]],device const Instance* instances [[buffer(3)]],
    constant Params &p [[buffer(4)]],
    Moving flock [[buffer(5)]],device const Vertex* birdsV [[buffer(6)]],device const Face* birdsF [[buffer(7)]],
    Moving wings [[buffer(8)]],device const Vertex* wingV [[buffer(9)]],device const Face* wingF [[buffer(10)]],
    texture2d<float, access::read_write> accum [[texture(0)]],
    Field f [[texture(1)]],Cloud vol [[texture(2)]],Field river [[texture(3)]],uint2 id [[thread_position_in_grid]]) {
    Data data{verts,inds,instances};
    uint sample=p.dim.w;
    uint base=ihash(id.x+id.y*98431u+p.mode.x*39817u);
    uint seed=ihash(base+sample*17813u);
    float timeOffset=(float(sample)+rnd(seed))/float(p.dim.z);
    float4 eye=mix(p.a.p,p.b.p,timeOffset),rt=mix(p.a.r,p.b.r,timeOffset),upv=mix(p.a.u,p.b.u,timeOffset),fw=mix(p.a.f,p.b.f,timeOffset);
    float2 jitter=fract(rand2(base+17)+float(sample)*float2(.754877666f,.569840291f));
    float2 screen=(2*(float2(id)+jitter)-float2(p.dim.xy))/float(p.dim.x)*float2(1,-1);
    float lens=rt.w*(.94f+.06f*dot(screen,screen));
    float3 rd=normalize(fw.xyz+lens*(screen.x*rt.xyz+screen.y*upv.xyz)),ro=eye.xyz;
    float3 sun=p.light.xyz;
    float dist=38000.f;
    float limit=rd.y<-.0001f?-(ro.y+.53f)/rd.y:50000.f;
    Hit hit=intersectWorld(scene,ro,rd,.02f,min(limit,dist));
    float opaque=hit.type==intersection_type::none?dist:hit.distance;
    float water=waterTrace(f,river,ro,rd,opaque,eye.w);
    float3 col;
    if(hit.type!=intersection_type::none && hit.distance<water){
        dist=hit.distance;
        col=shade(scene,data,f,hit,ro,rd,sun,seed+301);

    }else if(water<dist) {
        dist=water;
        col=shadeWater(scene,data,f,vol,river,ro,rd,sun,dist,eye.w,seed);

    } else col=skyColor(f,rd,sun,eye.w);
    if(p.misc.z>.5f){
        float3 motion=float3(0,0,18.7f)*(eye.w-p.light.w);
        float3 shifted=ro-motion;
        MotionHit gull=intersectMoving(flock,shifted,rd,.05f,dist);
        if(gull.type!=intersection_type::none) {
            dist=gull.distance;
            col=litBird(flock,MotionData{birdsV,birdsF},gull,shifted,rd,sun);
        } else if(abs(water-dist)<.01f) {
            float3 surface=shifted+rd*dist;
            float3 shadowRay=normalize(sun+.018f*(rand3(seed+2394)-.5f));
            if(intersectMoving(flock,surface,shadowRay,.03f,95).type!=intersection_type::none)col*=float3(.32f,.39f,.51f);
        }
    }
    if(dist<37800){
        float stratum=fract(rnd(base+67017)+float(sample)*.61803398875f);
        col=atmosphere(scene,vol,f,col,ro,rd,dist,sun,eye.w,stratum);
    }
    if(eye.w>14.f && eye.w<28.4f)col=cascade(f,vol,ro,rd,dist,eye.w,col,rnd(seed+779),false);
    if((p.mode.z&1u)==0)col=overcast(vol,ro,rd,sun,eye.w,dist,col,fract(rnd(base+19)+.618034f*float(sample)),p.dim.z>=6?1:0);
    if((eye.w>10.2f&&eye.w<16.9f)||(eye.w>20.32f&&eye.w<29.3f))
        col=droplets(river,ro,rd,p.b.p.xyz-p.a.p.xyz,sun,eye.w,dist,col,eye.w<18);
    if(p.misc.w>.5f && abs(screen.x)>.27f) {
        float3 local=normalize(float3(screen*lens,1.f));
        float3 offset=float3((rand2(seed+431)-.5f)*.00104f,0);
        MotionHit wing=intersectMoving(wings,offset,local,.015f,1.86f);
        if(wing.type!=intersection_type::none){
            float3 key=float3(dot(sun,rt.xyz),dot(sun,upv.xyz),dot(sun,fw.xyz));
            col=pinion(wings,MotionData{wingV,wingF},wing,f,offset,local,key,eye.w,seed);
        }
    }
    float4 old=sample==0?float4(0):accum.read(id);
    accum.write(old+float4(max(soot,col),dist),id);
}
// Geometry-only proximity test. Probe a sphere of rays at each centreline sample.
kernel void survey(Scene scene [[buffer(0)]],device const float4 *pts [[buffer(1)]],
    device float4 *result [[buffer(2)]],Field f [[texture(0)]],Field river [[texture(1)]],
    uint lane [[thread_index_in_threadgroup]],uint tg [[threadgroup_position_in_grid]]){
    threadgroup float2 values[256];
    float4 eye=pts[tg];
    float closest=40,under=1000;
    for(int i=0;i<8;i++){
        int j=int(lane)+i*256;
        float y=(float(j)+.5f)*(2.f/2048.f)-1;
        float2 sc=polar(2.39996323f*float(j))*sqrt(1-y*y);
        float3 dir=float3(sc.x,y,sc.y);
        Hit hit=intersectWorld(scene,eye.xyz,dir,.0001f,closest);
        if(hit.type!=intersection_type::none)closest=hit.distance;
    }
    float2 xy=eye.xz+.6f*(float2(lane%16,lane/16)-7.5f)/7.5f;
    under=eye.y-wave(f,river,xy,eye.w);
    values[lane]=float2(closest,under);
    threadgroup_barrier(mem_flags::mem_threadgroup);
    for(uint n=128;n>0;n/=2){
        if(lane<n)values[lane]=min(values[lane],values[lane+n]);
        threadgroup_barrier(mem_flags::mem_threadgroup);
    }
    if(lane==0)result[tg]=float4(values[0],eye.y-wave(f,river,eye.xz,eye.w),eye.w);
}
kernel void wallSample(Scene scene [[buffer(0)]],device float2* depths [[buffer(1)]],uint2 id [[thread_position_in_grid]]){
    float z=329.f+float(id.x);
    float3 point=float3(channelX(z),.5f+float(id.y),z);
    float2 d;
    for(int i=0;i<2;i++){
        Hit hit=intersectWorld(scene,point,float3(float(2*i-1),0,0),0,160,2u);
        d[i]=hit.type==intersection_type::none?160:hit.distance;
    }
    depths[id.x+id.y*400]=d;
}
