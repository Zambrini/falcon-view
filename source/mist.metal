constant float2 pool=float2(-41.57f,469.8f);
// Veil spilling over the ledge on the west wall. The advection coordinate is
// release time, so the threads accelerate and lengthen in free fall.
inline float3 cascade(Field f,Cloud c,float3 origin,float3 d,float range,float t,float3 behind,float jitter,bool reflected){
    if(origin.z<-370||origin.z>515)return behind;
    float3 inv=copysign(1.f/max(abs(d),float3(.00001f)),d);
    float3 t0=(float3(-54,-.5f,457)-origin)*inv;
    float3 t1=(float3(-29,53,487)-origin)*inv;
    float3 near=min(t0,t1),far=max(t0,t1);
    float start=max(.03f,max(near.x,max(near.y,near.z)));
    float finish=min(range,min(far.x,min(far.y,far.z)));
    if(start>=finish)return behind;
    float3 sum=0;
    float trans=1;
    float stride=clamp(.062f+start*.00132f,.067f,.32f)*(reflected?1.87f:1.f);
    for(int i=0;i<222&&trans>.015f;i++){
        float z=start+stride*(float(i)+jitter);
        if(z>finish)break;
        float3 p=origin+z*d;
        float fall=max(51.98f-p.y,0.f);
        float age=sqrt(fall*.20387f);
        float life=age*.306f;
        float2 local=p.xz-pool;
        float release=t-age;
        float plume=0;
        if(p.y<13.f) {
            float3 uv=float3(local.x-.55f*p.y,p.y*.915f,local.y-.1f*p.y);
            float4 a=cloudTex(c,uv/15+float3(-.073f,-.121f,.03f)*t);
            float4 b=cloudTex(c,uv/4.6f+float3(.02f,-.24f,-.07f)*t);
            float radius=length(float3(uv.x*.196f,uv.y*.17f,uv.z*.132f));
            float spray=dot(a-.5f,float4(.62f,.47f,.38f,.22f))+dot(b-.5f,float4(.25f,.23f,.14f,.09f));
            plume=.25f*sstep(1.48f,.25f,radius-.67f*spray)+.48f*sstep(.86f,.16f,radius-.41f*spray);
            plume*=saturate(.7f+1.49f*spray);
        }
        if(p.y>=13.f&&abs(p.x+44.f)>5.f)continue;
        float2 fallUV=float2((p.z-471.1f+.42f*age)/(.84f+.66f*life),release);
        float4 thread0=field(f,fallUV*float2(.661f,1.56f));
        float4 grain=field(f,fallUV*float2(3.8f,4.9f)+.6f*thread0.gb);
        float4 detail=field(f,fallUV*float2(14.2f,11.4f)+grain.gb*.29f);
        float part=abs(fallUV.x)+.5f*(thread0.g-.5f);
        float x=p.x+46.77f-1.601f*age-(.16f+life*.95f)*(thread0.r-.48f)-.56f*(grain.g-.5f);
        x-=.52f*life*noise(f,float2(p.z*.39f,release*.42f));
        float width=.23f+.84f*life*life+.15f*(thread0.b-.5f);
        float face=sstep(width+.21f,.07f,abs(x));
        float tendril=sstep(5.72f,1.14f,part)+.2f*sstep(6.86f,4.4f,part);
        float twist=noise(f,float2(fallUV.x*.96f,2+t*.061f));
        float thickness=.42f+.62f*twist+2.17f*(thread0.g-.5f)+1.57f*(grain.b-.38f)+1.03f*(detail.g-.5f);
        float density=face*(1.18f-life*.89f)*tendril*max(.002f,thickness)*3.1f;
        density+=sstep(width*2.7f+.49f,0,abs(x))*.109f*tendril*life*grain.g;
        density*=sstep(0,5,fall);
        float total=density+plume;
        if(total<.0002f)continue;
        float dh=(.76f+.24f*(1-trans))*(.25f+.79f*grain.g+.57f*detail.g)*(.84f+.34f*thread0.g);
        float3 cold=float3(.395f,.539f,.717f)*dh*(.79f+.41f*(1-life));
        float3 energy=mix(cold,float3(.225f,.306f,.385f),plume/total);
        energy*=.8f+.2f*sstep(.0f,7,p.y);
        energy=air(energy,origin,d,z,float3(.054f,.41f,.905f));
        float delta=exp(-total*stride);
        sum+=energy*trans*(1-delta);trans*=delta;
    }
    return sum+trans*behind;
}
