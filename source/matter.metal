inline float3 landColor(Surface s,Field f,float range,thread float3& N){
    float3 p=s.p;
    float2 uv=projectRock(p);
    float4 a=field(f,uv*.053f),b=field(f,uv*.4f),c=field(f,uv*2.47f),d=field(f,uv*14.9f);
    float k=dot(float4(a.g,b.g,c.g,d.g)-.5f,float4(1,.68f,.41f,.3f));
    float sharp=sstep(3200,40,range);
    float veins=abs(fBm(f,uv*float2(.011f,.57f)+a.g));
    N=normalize(N+float3(b.r-c.b,b.b-d.g,c.r-b.g)*(.39f+.23f*sharp));
    float3 stone=mix(float3(.084f,.083f,.08f),float3(.39f,.354f,.294f),saturate(.41f+k));
    stone*=.75f+.44f*c.b-.29f*sstep(.4f,.65f,veins);
    stone*=.52f+.48f*sstep(0,.12f,a.a+.052f*(b.g-.5f));
    float snow=sstep(540,955,p.y+119*k+67*a.r+139*(s.tint.r-.5f));
    snow*=sstep(.96f-.55f*snow,1.15f-.5f*snow,N.y+k*.31f);
    float grass=sstep(.5f,.8f,N.y+k*.31f)*sstep(575,376,p.y)*sstep(1,11,p.y);
    float3 moss=mix(float3(.037f,.064f,.022f),float3(.215f,.229f,.071f),saturate(.46f+1.5f*k));
    float3 ground=mix(stone,moss,grass);
    ground*=.5f+.5f*sstep(.4f,1.9f,p.y);
    return mix(ground,float3(.835f,.89f,.94f),snow);
}
inline float3 granite(Surface s,Field f,float range,thread float3 &n){
    float3 p=s.p;
    float2 uv=projectRock(p);
    float2 side=float2(p.x*.74f-p.z*.72f,p.y-.086f*p.z);
    uv*=s.kind==5?.81f:1.51f;
    float4 a=field(f,uv*.123f);
    float4 b=field(f,rot(side*.86f)+a.r*.087f);
    float4 c=field(f,uv*3.8f+b.g*.11f);
    float4 d=field(f,rot(uv)*22.f+a.r);
    float2 strat=float2(uv.x,p.y-.228f*p.x+.132f*p.z+.14f*b.g);
    float grain=fBm(f,strat*float2(.19f,2.05f)+a.gb*.081f);
    float thin=fBm(f,strat*float2(.4f,7.7f)+b.gb*.15f);
    float streak=fBm(f,float2(uv.x+.32f*uv.y,uv.y)*float2(.77f,.029f)+b.bg*.07f);
    float k=dot(float4(a.g,b.g,c.g,d.g)-.5f,float4(.63f,.48f,.4f,.37f))+.29f*grain+.14f*thin;
    float cracks=sstep(.012f,.143f,b.w+.13f*(c.g-.45f))*(.68f+.32f*sstep(.006f,.13f,c.a));
    float line=1-sstep(.0f,.085f,abs(grain+.26f*b.g-.17f));
    float lichen=sstep(.23f,.46f,k+streak*.31f+.21f*(d.g-.43f)+n.y*.12f);
    float3 albedo=mix(float3(.073f,.079f,.093f),float3(.369f,.336f,.294f),saturate(.47f+.83f*k+.22f*streak));
    albedo*=.72f+.17f*cracks+.15f*line+.14f*thin;
    albedo*=.54f+.46f*sstep(.003f,.096f,a.a+.13f*(b.g-.5f));
    albedo=mix(albedo,float3(.134f,.141f,.048f),.75f*lichen);
    float3 warp=float3(b.r-a.b,grain+thin,c.r-b.b)*.19f;
    float3 chip=float3(d.r-c.b,d.g-c.r,d.b-c.g)*.38f;
    n=normalize(mix(n,s.gn,.36f)+warp+chip*sstep(450,23,range));
    float wet=1-sstep(.15f,1.38f,p.y+(c.r-.5f)*.35f+.61f*(a.r-.5f));
    return albedo*s.tint.rgb*(1.f-.51f*wet);
}
inline float3 shade(Scene scene,Data data,Field f,Hit hit,float3 o,float3 rd,float3 sun,uint seed){
    float3 p=o+hit.distance*rd;
    Surface s=getSurface(data,hit,p,rd);
    float3 N=s.n;
    bool leaves=s.kind==3||s.kind==4;
    bool wood=s.kind==2;
    float3 albedo;
    if(leaves) {
        albedo=s.tint.rgb*(s.kind==3?float3(.29f,.4f,.245f):float3(.49f,.45f,.38f));
    } else if(wood) {
        albedo=s.tint.rgb*float3(.56f,.43f,.37f);
    } else if(s.kind==1||s.kind==5)albedo=granite(s,f,hit.distance,N);
    else albedo=landColor(s,f,hit.distance,N);
    float3 bias=s.gn*(.0013f+.0000021f*hit.distance);
    float3 sunRay=normalize(sun+.0098f*(rand3(seed)-.5f));
    float visible=occluded(scene,p+bias,sunRay,.001f,17800)?0.f:1.f;
    float ao=s.kind==0?s.tint.g*s.tint.g:s.tint.a;
    float nDotL=saturate(dot(N,sun));
    float3 indirect=dome*(.54f+.46f*N.y)*ao+.029f;
    if(leaves) {
        float back=sq(saturate(dot(sun,rd)));
        float light=.72f*abs(dot(N,sun))+.29f+.65f*back;
        indirect=dome*(.52f+.27f*N.y)*ao+.045f;
        return albedo*(indirect+solar*light*visible);
    }
    if(p.y<690.f){
        float3 rayDir=hemi(s.gn,rand2(seed+319));
        if(occluded(scene,p+bias,rayDir,.003f,15.5f))
            indirect*=float3(.37f,.344f,.27f);
    }
    float3 col=albedo*(indirect+solar*visible*nDotL);
    if(p.y<2.3f){
        float gloss=pow(saturate(dot(normalize(sun-rd),N)),88.f);
        col+=(.25f*dome*sq(1.f-saturate(dot(N,-rd)))+.419f*solar*gloss*visible)*sstep(2.3f,.24f,p.y);
    }
    return col;
}
