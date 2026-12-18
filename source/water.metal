constexpr sampler flowSampler(coord::normalized,filter::linear,address::clamp_to_zero);
inline float channelX(float z) {
    return 30*(1-cos(max(z,0.f)*.0112f))+6.5f*sin(z*.015f)-56*sstep(225,475,z)
        +100*sstep(660,1180,z)-55*sstep(-50,-385,z)+28*sstep(-90,-190,z);
}
inline float4 current(Field river,float2 xz) {
    float4 w=river.sample(flowSampler,(xz+float2(128,430))/float2(256,1280));
    if(abs(xz.y-pool.y)<14.f) {
        float2 diff=(xz-pool)*float2(.214f,.152f);
        float foam=sstep(1.87f,.52f,length(diff));
        w.rg=max(w.rg,float2(foam,1.12f*foam));
    }
    return w;
}
inline float2 drift(float2 xz,float t){
    float x=xz.x-channelX(xz.y);
    return float2(x,xz.y-2.57f*t);
}
// Fluid displacement, in metres. The flowing waves meet standing waves at the rocks.
inline float wave(Field f,Field river,float2 xz,float t) {
    float2 q=drift(xz,t);
    float4 w=current(river,xz);
    float swell=noise(f,q*float2(.34f,.68f)+float2(.3f,-.09f)*t);
    float crossWind=noise(f,rot(q,.82f,-.573f)*1.08f+float2(.417f,.31f)*t);
    float crests=fBm(f,q*float2(.91f,1.91f)+.3f*crossWind);
    float roll=fBm(f,rot(q*.17f)+.171f*t);
    float base=.052f*swell+.021f*crossWind+.016f*crests+.061f*roll;
    float eddy=noise(f,q*float2(1.17f,1.62f)+.45f*float2(crests,swell));
    float h=.099f*w.g+w.r*(.183f*crossWind+.112f*crests+.085f*eddy);
    return base+h;
}
inline float waterTrace(Field f,Field river,float3 o,float3 rd,float maxD,float t){
    if(rd.y>-.00003f)return 50000;
    float inv=-1.f/rd.y,plane=o.y*inv;
    if((o.y-.45f)*inv>maxD)return 50000;
    if(o.y>64.f||plane>550.f)return plane;
    float start=max(.01f,(o.y-.37f)*inv);
    float end=min(maxD,plane+.43f*inv);
    float last=start;
    for(int k=0;k<42;k++) {
        float3 p=o+rd*start;
        float h=wave(f,river,p.xz,t);
        float d=p.y-h;
        if(d<.0006f){
            if(d>0||k==0)return start;
            float lo=last,hi=start;
            for(int j=0;j<4;j++){
                float mid=.5f*(lo+hi);
                float3 a=o+mid*rd;
                if(a.y>wave(f,river,a.xz,t))lo=mid;else hi=mid;
            }
            return mix(lo,hi,.5f);
        }
        if(start>=end)return 50000;
        float w=current(river,p.xz).x;
        last=start;
        start=min(end,start+clamp(d/(.25f-rd.y+w*.84f),.003f,.71f+plane*.023f));

    }
    return plane;
}
inline float3 waveNormal(Field f,Field river,float2 xz,float t,float dist,float energy){
    float h=clamp(dist*.00047f,.012f,.119f);
    float2 l=float2(h,0);
    float2 slope=float2(
        wave(f,river,xz+l,t)-wave(f,river,xz-l,t),
        wave(f,river,xz+l.yx,t)-wave(f,river,xz-l.yx,t))/(2*h);
    float2 q=drift(xz,t);
    float2 fine=field(f,rot(q*float2(5.1f,7.3f))+.14f*t).rg-.5f;
    fine+=.73f*(field(f,rot(q*18.f,.67f,-.74f)-.56f*t).br-.5f);
    slope+=fine*(.132f+.43f*energy)*sstep(250,13,dist);
    return normalize(float3(-slope.x,1,-slope.y));
}
inline float3 waterSky(Field f,Cloud vol,float3 p,float3 r,float3 sun,float t){
    float3 sky=skyColor(f,r,sun,t,true);
    float mu=saturate(dot(r,sun));
    float3 pt=p+r*(489.f/max(.045f,r.y));
    float cover=cloudMass(vol,pt,t,1)+.7f*cloudMass(vol,pt+r*109.f,t,1);
    float3 base=mix(float3(.49f,.6f,.73f),float3(1.2f,1.03f,.86f),p5(mu));
    return mix(sky,base,saturate(23*cover)*.84f)+solar*3.5f*pow(mu,1468.f);
}
inline float3 shadeWater(Scene scene,Data data,Field f,Cloud vol,Field river,float3 o,float3 rd,float3 sun,float range,float t,uint seed){
    float3 p=o+rd*range;
    float2 xz=p.xz,q=drift(xz,t);
    float4 w=current(river,xz);
    float3 n=waveNormal(f,river,xz,t,range,w.x);
    float3 refl=reflect(rd,n);
    float ndv=saturate(dot(-rd,n));
    float F=.039f+.961f*p5(1.f-ndv);
    float3 sunRay=normalize(sun+.009f*(rand3(seed+1781)-.5f));
    float lit=occluded(scene,p+up*.056f,sunRay,.02f,8600)?0.f:1.f;
    float3 incident=float3(.17f,.267f,.384f)+lit*.81f*solar;
    float3 transmit=refract(rd,n,.7504f);
    if(transmit.y>-.15f)transmit=refract(rd,up,.7504f);
    Hit bed=intersectWorld(scene,p,transmit,.002f,14.7f);
    float depth=bed.type==intersection_type::none?14.7f:bed.distance;
    float3 absorption=exp(-depth*float3(.94f,.389f,.342f));
    float variation=fBm(f,q*float2(.13f,.057f))*.19f+fBm(f,xz*.034f)*.22f;
    float3 deep=float3(.0045f,.058f,.064f)*(1+variation*2.6f)*(.39f+.87f*lit)*(.93f-.62f*n.z);
    deep+=float3(.009f,.068f,.024f)*saturate(.6f+.37f*variation)*exp(-.178f*depth)*(.6f+.4f*lit);
    float3 bath=deep;
    if(bed.type!=intersection_type::none) {
        float3 bottom=p+depth*transmit;
        Surface s=getSurface(data,bed,bottom,transmit);
        float2 plane=projectRock(bottom);
        float4 texture=field(f,plane*2.1f);
        float4 grit=field(f,plane*12.23f);
        float network=field(f,plane*2.42f+.31f*grit.rg+t*.19f).a;
        float caustic=(1-sstep(.015f,.09f,network))*.59f;
        float sunThrough=(.92f+caustic)*saturate(.64f+.34f*s.n.y);
        float3 pebble=mix(float3(.039f,.042f,.035f),float3(.23f,.214f,.151f),saturate(1.15f*grit.g+.21f*texture.r));
        pebble*=saturate(texture.a*1.49f+.57f)*(.49f+.51f*grit.r);
        bath=mix(deep,pebble*incident*sunThrough,absorption);
    }
    // A grazing reflection can strike another wave before leaving the river.
    // Fold these micro-facets toward the horizon to avoid reflecting the river bed.
    refl=normalize(float3(refl.x,abs(refl.y)+.003f,refl.z));
    float3 mirrorOrigin=float3(xz.x,max(.029f,p.y+.015f),xz.y);
    Hit hit=intersectWorld(scene,mirrorOrigin,refl,.008f,13400);
    float3 mirror;
    if(hit.type!=intersection_type::none) {
        mirror=shade(scene,data,f,hit,mirrorOrigin,refl,sun,seed+7);
        mirror=air(mirror,mirrorOrigin,refl,hit.distance,sun);
    } else {
        mirror=waterSky(f,vol,p,refl,sun,t);
    }
    if(t>19.2f&&t<27.95f)mirror=cascade(f,vol,mirrorOrigin,refl,hit.type==intersection_type::none?900.f:hit.distance,t,mirror,rnd(seed+301),true);
    float highlight=pow(saturate(dot(refl,sun)),2100.f);
    mirror+=solar*highlight*lit*4.6f;
    float3 water=mix(bath,mirror,min(.975f,F));
    float2 uv=q+float2(.327f,.15f)*fBm(f,q*.85f);
    float4 web=field(f,uv*float2(1.4f,.71f));
    float4 spume=field(f,uv*float2(7.31f,4.87f)+.663f*web.gb+t*.132f);
    float patches=fBm(f,uv*float2(.27f,.178f)+web.br*.26f);
    float contact=sstep(.27f,.048f,depth)*sstep(-.12f,.37f,w.r+.18f);
    float2 swirls=float2(fBm(f,uv*.61f),fBm(f,uv*.53f+3.f));
    float4 flow=current(river,xz+.47f*swirls+.79f*(web.rg-.5f)+.9f*float2(patches,swirls.x));
    float froth=.29f*w.g+.71f*flow.g;
    float energy=.48f*w.r+.52f*flow.r;
    float potential=froth*.57f+energy*(.225f+.29f*patches)+.34f*contact;
    potential+=energy*(p.y*.91f+.35f*(1-n.y))+.13f*patches;
    float bubbles=.61f*web.g+.51f*spume.g+.19f*spume.r+.19f*web.a;
    float foam=sstep(.954f,1.443f,bubbles+potential);
    foam*=sstep(.053f,.386f,potential+.17f*web.a);
    float flecks=field(f,rot(uv*18.f)).r;
    foam+=sstep(.71f,.87f,flecks)*sstep(.078f,.67f,froth+.11f*web.g)*.71f;
    float3 spray=(float3(.232f,.343f,.458f)+lit*solar*.49f)*(.52f+.45f*spume.g+.21f*web.g)*(.67f+.31f*n.y);
    water=mix(water,water*float3(1.36f,1.32f,1.21f)+float3(.017f,.054f,.048f),saturate(energy*.7f));
    water=mix(water,spray,saturate(foam));
    return water;
}
// Airborne droplets. Each layer is fixed in world space, with subframe
// travel integrated as a short projected segment on its tangent plane.
inline float3 droplets(Field river,float3 o,float3 rt,float3 vel,float3 sun,float t,float maxDist,float3 color,bool falling) {
    float cloud=window(10.25f,12.41f,15.38f,16.82f,t);
    float skim=window(20.39f,21.07f,28.68f,29.3f,t);
    float amount=falling?cloud:skim;
    if(amount<=0.f)return color;
    float3 ro=falling?float3(o.x,o.z,-o.y):o;
    float3 d=falling?float3(rt.x,rt.z,-rt.y):rt;
    float3 dv=falling?float3(vel.x,vel.z,-vel.y):vel;
    if(d.z<.16f)return color;
    float2 slope=d.xy/d.z;
    float cell=falling?1.348f:.643f;
    float shutter=falling?1.24f:.84f;
    float2 shift=(dv.xy-slope*dv.z)*.5f*shutter;
    float speed=length(shift);
    shift*=min(1.f,.212f*cell/max(.0001f,speed));
    float start=floor(ro.z/cell);
    float fallMist=1-sstep(1.4f,12.f,abs(o.z-470));
    float haze=0;
    int planes=falling?15:25;
    for(int i=0;i<planes;i++){
        int id=int(start)+i;
        uint key=ihash(as_type<uint>(id)+79221);
        float plane=(float(id)+.12f+.76f*rnd(key))*cell;
        float depth=(plane-ro.z)/d.z;
        if(depth<.11f)continue;
        if(depth>maxDist)break;
        float2 uv=ro.xy+slope*(plane-ro.z);
        if(!falling && (uv.y>1.42f+6.4f*fallMist||uv.y<-.01f))continue;
        float2 p=uv/cell+rand2(key+1)*12;
        int2 ij=int2(floor(p));
        uint code=ihash(key+lattice(ij,2048));
        float val=rnd(code);
        if(val>(falling?.086f+.241f*amount:.42f))continue;
        float2 center=.225f+.55f*rand2(code+11);
        float2 q=(fract(p)-center)*cell;
        float along=clamp(dot(q,shift)/(dot(shift,shift)+.000001f),-1.f,1.f);
        float perp=length(q-shift*along);
        float size=mix(.0011f,.0091f,pow(rnd(code+13),2.66f));
        float width=size+depth*.00054f;
        if(perp>2.1f*width)continue;
        float power=amount;
        if(!falling) {
            float atFall=1-sstep(1.6f,10.f,length(float2(uv.x,plane)-pool));
            float energy=current(river,float2(uv.x,plane)).r;
            float h=max(.1f,uv.y);
            power=skim*max(energy*sstep(1.32f,.16f,h),atFall*sstep(6.4f,1.25f,h));
            power*=1.9f;
        }
        float alpha=power*(1-sstep(.18f*width,1.97f*width,perp));
        alpha*=sstep(.18f,1.26f,depth)*sstep(planes*cell,planes*cell*.52f,depth);
        alpha*=size/width*min(.55f,1.95f*width/(.003f+speed));
        haze+=alpha*(.68f+.55f*rnd(code+43))*(1-.47f*sq(along));
    }
    float3 glint=falling?float3(.67f,.792f,.93f):float3(.552f,.719f,.849f)+solar*.39f*pow(saturate(dot(sun,rt)),3.f);
    return mix(color,glint,saturate(haze*1.24f));
}
