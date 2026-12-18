// Sun and diffuse radiance are relative to a white, sun-facing Lambertian surface.
constant float3 solar=float3(1.74f,1.26f,.802f);
constant float3 dome=float3(.182f,.267f,.405f);
constant float3 extinction=float3(.000092f,.000123f,.000176f);
inline float3 skyColor(Field f,float3 d,float3 sun,float time,bool reflected=false) {
    float mu=saturate(dot(d,sun)),h=max(d.y,.006f);
    float3 horizon=float3(.83f,.91f,1.04f);
    float3 sky=mix(float3(.018f,.088f,.251f),horizon,exp(-h*5.9f));
    sky*=.78f+.26f*mu*mu;
    sky+=float3(1,.769f,.51f)*(.152f*pow(mu,5.f)+.38f*pow(mu,33.f)+.98f*pow(mu,180.f)+2.79f*pow(mu,1470.f));
    float2 uv=d.xz/h;
    float2 st=rot(uv*.68f,.61f,.79f);
    st.y+=.155f*noise(f,st*.9f)+.047f*fBm(f,st*3.2f);
    float veil=fBm(f,st*float2(.65f,2.4f)+float2(time*.00071f,0))+.37f*fBm(f,st*float2(2.32f,14));
    veil+=.14f*fBm(f,st*float2(7.8f,32.1f));
    float cloudCover=.61f+.39f*sstep(-.48f,.55f,fBm(f,st*.96f+12.73f));
    sky=mix(sky,float3(1,.99f,.97f)+solar*.48f*pow(mu,7.f),.42f*cloudCover*sstep(.077f,.92f,veil)*sstep(.015f,.24f,d.y));
    // The fine capillary ripples unresolved by the water surface spread
    // the reflected solar disc without adding energy to the highlights.
    sky+=solar*(reflected?10.25f*pow(mu,4310.f):104.f*sstep(.999971f,.999983f,mu));
    return sky;
}
inline float3 air(float3 color,float3 o,float3 d,float dist,float3 sun){
    float h=max(0.f,o.y+d.y*dist*.45f);
    float3 optical=extinction*dist*exp(-h*.00055f);
    optical+=float3(.00026f,.00029f,.00036f)*dist*exp(-h*.0047f);
    float3 T=exp(-optical);
    float co=saturate(dot(sun,d));
    float3 fog=float3(.34f,.46f,.694f)+solar*(.04f*co+.12f*pow(co,8.f)+.42f*pow(co,85.f));
    fog*=.72f+.28f*sstep(0,560,h);
    return mix(fog,color,T);
}
// A broken mountain inversion. Erosion and the local shear are in world space,
// so the same billows can be seen above, inside, and below the cloud deck.
inline float cloudMass(Cloud tex,float3 pos,float t,float level) {
    float3 p=pos+float3(-1.52f,.12f,-.47f)*(t-8);
    // Wind tears off the highest crests, leaving shreds of cloud close to
    // the eye. Follow the shear on the upper edge across the saddle.
    float cap=0;
    if(p.y>550 && p.x>-229 && p.x<202 && p.z<-302 && p.z>-870) {
        float3 v=p-float3(-29,697,-656);
        float3 w=p-float3(23,647,-352);
        float plume=1.f-length(v*float3(.0068f,.0148f,.00683f));
        float fracture=1.f-length(w*float3(.023f,.028f,.032f));
        if(max(plume,fracture)>-.36f) {
            float4 block=cloudTex(tex,p/402.f+float3(.5f,.11f,.38f))-.5f;
            float4 fray=cloudTex(tex,p/113.f+block.rgb*.087f+float3(0,-.01f*t,0))-.5f;
            float4 detail=cloudTex(tex,p/36.f+.032f*fray.gbr)-.5f;
            float micro=dot(fray,float4(.39f,.28f,.19f,.175f))+dot(detail,float4(.141f,.153f,.095f,.065f));
            float tuft=plume+dot(block,float4(.94f,.48f,.28f,.13f))+.79f*micro;
            float filament=fracture+dot(block,float4(.41f,.51f,.28f,.24f))+micro;
            cap=.0167f*sstep(.21f,.787f,tuft)+.024f*sstep(.091f,.51f,filament);
            cap*=window(555.f,593.f,752.f,777.f,p.y)*sstep(-318.f,-349.f,p.z);
        }
    }
    if(pos.y>=715.f)return cap;
    float h=(p.y-512.f)/183.f;
    float3 uc=p/1610.f+float3(.62f,.75f,.127f);
    float4 large=cloudTex(tex,uc*.377f+float3(.19f,-.116f,.54f));
    float4 cell=cloudTex(tex,uc+float3(0,.013f*large.r,.022f*large.g));
    float base=dot(cell-.5f,float4(.92f,.48f,.269f,.141f))+.65f*(large.r-.5f)+.26f*(large.b-.5f);
    base+=.113f-.383f*sq(h+.16f*(large.r-.5f))-.18f*sstep(-.5f,-1.f,h);
    float2 local=p.xz-float2(0,-198-p.y*.355f);
    float4 tuft=cloudTex(tex,p/259.f+float3(.33f,.23f,.097f));
    float tangle=dot(tuft-.5f,float4(.84f,.74f,.38f,.24f));
    float edge=local.y+.27f*local.x+16.f*(cell.b+cell.r-1)+26.f*tangle;
    float gap=max((edge-15.f)/(46.f+56.f*sstep(452,625,p.y)),max(-edge/102.f,max(-local.x/213.f,local.x/114.f)));
    gap+=.28f*(cell.g-.5f)+.19f*(cell.a-.5f)+.18f*(large.b-.5f);
    base-=.67f*sstep(1.49f,.87f,gap);
    base+=.173f*sstep(155,51,length(p.xz-float2(14,-235)))*sstep(62,115,local.y);
    base-=.328f*sstep(310.f,820.f,p.z)*sstep(1490.f,680.f,abs(p.x));
    base-=.122f*sstep(.38f,.84f,large.g);
    float curl=p.z+286.f+.11f*(p.y-475.f)+.28f*(p.x+10.f);
    curl+=sstep(5,59,abs(p.x+14.f))*(14.f*sin(.072f*p.x+.011f*p.y)+33.f*tangle)+6.2f*tangle;
    float puff=sq((p.x+5.f)/101.f)+sq((p.y-475.f)/47.f)+sq(curl/24.f);
    base=max(base,.608f*(1.f-puff)+.38f*(cell.g-.5f)+.29f*(cell.b-.5f));
    if(base<-.12f)return cap;
    float4 fine=cloudTex(tex,p/341.f+float3(0,.13f+t*.00022f,.57f));
    base+=dot(fine-.5f,float4(.181f,.202f,.142f,.087f));
    if(level<.9f && base>-.06f) {
        float4 wisps=cloudTex(tex,p/69.7f+float3(.91f,.26f,-t*.0013f));
        base+=(1-level)*dot(wisps-.5f,float4(.099f,.091f,.075f,.054f));
    }
    return cap+sstep(-.034f,.42f,base)*(.052f+.052f*sstep(1.2f,.45f,puff))*window(333,374,661,715,p.y);
}
inline float transSun(Cloud vol,float3 p,float3 sun,float time) {
    if(p.y>706.f)return 1;
    float d=max((350.f-p.y)/sun.y,0.f),tot=(704.f-max(350.f,p.y))/sun.y;
    float optical=0;
    for(int j=0;j<7;j++){
        float k=d+tot*(float(j)+.5f)/7;
        optical+=cloudMass(vol,p+sun*k,time,1)*tot/7;
    }
    return .16f+.84f*exp(-.79f*optical);
}
inline float cloudLight(Cloud vol,float3 p,float3 sun,float t,float scale){
    float tau=0;
    float step=5;
    for(int k=0;k<8;k++){
        if(p.y>777)break;
        tau+=cloudMass(vol,p+sun*(.5f*step),t,.65f+.35f*scale)*step;
        p+=sun*step;
        step*=1.61f;
    }
    return tau;
}
inline float phaseHG(float g,float cosT){float q=1+g*g-2*g*cosT;return (1-g*g)/(q*sqrt(q));}
inline float3 overcast(Cloud vol,float3 o,float3 rd,float3 sun,float t,float maxDist,float3 behind,float jitter,int quality) {
    float k=1/(abs(rd.y)>.0001f?rd.y:.0001f);
    float a=(333.f-o.y)*k,b=(777.f-o.y)*k;
    float lo=max(.04f,min(a,b)),hi=min(min(maxDist,14500.f),max(a,b));
    if(hi<=lo)return behind;
    float d=lo;
    float mu=dot(rd,sun);
    float hg=.255f*phaseHG(.73f,mu)+.40f*phaseHG(.39f,mu)+.345f*phaseHG(-.2f,mu);
    float3 sum=0;
    float transmit=1;
    int maxSteps=quality>0?280:170;
    for(int i=0;i<maxSteps && d<hi && transmit>.006f;i++) {
        float step=clamp(1.80f+.0103f*d,2.2f,39.f)*(quality>0?.83f:1.32f);
        step=min(step,hi-d);
        float depth=d+jitter*step;
        float3 p=o+rd*depth;
        d+=step;
        float detail=sstep(350,2200,depth);
        float mass=cloudMass(vol,p,t,detail);
        if(mass<.000025f)continue;
        float tau=cloudLight(vol,p,sun,t,detail);
        float lighting=sstep(340,655,p.y);
        float powder=.53f+.47f*(1-exp(-mass*93.f));
        float multi=.35f*exp(-.37f*tau)+.117f*exp(-.095f*tau);
        float direct=.985f*hg*exp(-.986f*tau);
        float3 sky=float3(.201f,.33f,.605f)*(.132f+.45f*lighting+.19f*exp(-.49f*tau));
        float3 color=sky+solar*(.646f*direct+multi)*powder;
        if(depth<88.f && o.y<681) {
            float4 trace=cloudTex(vol,p/131.f+float3(-t*.012f,t*.001f,.09f))-.5f;
            float warp=dot(trace,float4(1.42f,.61f,.374f,.21f));
            float gust=sstep(88,24,depth)*window(432,473,612,658,p.y);
            color*=1+gust*(.13f*warp+.078f*dot(sun,rd));
            color+=gust*solar*(.017f+.014f*warp)*sstep(-.87f,.69f,mu);
        }
        color=air(color,o,rd,depth,sun);
        float tr=exp(-mass*step);
        sum+=transmit*(1-tr)*color;
        transmit*=tr;
    }
    return sum+transmit*behind;
}
// The low-altitude mist has a much shorter scale height than the clear air.
// Stratified shadow rays give light shafts coherent with the geometry.
inline float3 atmosphere(Scene scene,Cloud vol,Field field2,float3 c,float3 o,float3 d,float dist,float3 sun,float t,float xi) {
    float h=max(0.f,o.y+.488f*d.y*dist);
    float co=dot(sun,d);
    float deep=sstep(525,150,o.y);
    float low=exp(-.0048f*h);
    float3 optical=extinction*dist*exp(-h*.00035f);
    optical+=dist*low*float3(.00031f,.000362f,.000407f);
    float3 T=exp(-optical);
    float3 haze=mix(float3(.267f,.384f,.56f),float3(.081f,.156f,.263f),deep);
    haze+=solar*.034f*saturate(.67f*co+.36f);
    float3 p=o+dist*xi*d;
    float vis=occluded(scene,p,sun,.08f,14200.f,3u)?0.f:1.f;
    float aa=transSun(vol,p,sun,t);
    float s=.26f+.74f*aa;
    float3 hit=o+dist*d;
    if(hit.y<673.f) {
        float penumbra=transSun(vol,hit,sun,t);
        c*=.772f+.228f*penumbra;
    }
    float forward=pow(saturate(co),7.f);
    float phase=.093f+.085f*sq(co)+.209f*forward+.52f*pow(saturate(co),37.f);
    float relative=exp(-max(0.f,p.y)*.0036f);
    float wisps=.67f+.52f*cloudTex(vol,p*.00135f+float3(.024f,-.516f,-.001f*t)).r;
    float3 sunlit=solar*(phase*vis*s)*(.65f+.35f*relative)*wisps;
    float3 radiance=(1-T)*(haze+sunlit);
    float mist=exp(-.033f*max(0.f,p.y));
    float canyon=window(184,353,731,924,p.z);
    float scatter=.00029f+.00032f*canyon;
    float eddies=fBm(field2,float2(p.x*.013f+.002f*t,p.z*.011f));
    radiance+=min(dist,760.f)*mist*scatter*(.66f+.65f*eddies)*(float3(.055f,.102f,.164f)+solar*(.09f+.36f*forward)*vis);
    float lake=sstep(702.f,789.f,o.z);
    radiance*=1.f-lake*.205f;
    return c*T+radiance;
}
