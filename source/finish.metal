constexpr sampler linearClamp(coord::normalized,filter::linear,address::clamp_to_edge);
kernel void diffuseLight(Field src [[texture(0)]],texture2d<float, access::write> dst [[texture(1)]],
    constant float& scale [[buffer(0)]],uint2 id [[thread_position_in_grid]]) {
    float2 step=1.f/float2(dst.get_width(),dst.get_height());
    float2 uv=(float2(id)+.5f)*step;
    float3 sum=0;
    for(int i=-1;i<=1;i++)for(int j=-1;j<=1;j++){
        float weight=(i==0?.5f:.25f)*(j==0?.5f:.25f);
        sum+=weight*src.sample(linearClamp,uv+step*.756f*float2(i,j)).rgb;
    }
    dst.write(float4(sum*scale,1.f),id);
}
inline float3 film(float3 x){
    x=max(x,soot);
    x=mulCol(x,.955f);
    float3 mapped=(x*(2.51f*x+.03f))/(x*(2.43f*x+.614f)+.148f);
    float3 shoulder=mix(mapped,float3(lum(mapped)),.36f*sstep(.62f,1.12f,lum(mapped)));
    return saturate(mulCol(shoulder,1.094f));
}
kernel void resolve(Field accum [[texture(0)]],Field g0 [[texture(1)]],Field g1 [[texture(2)]],Field g2 [[texture(3)]],
    Field g3 [[texture(4)]],Field g4 [[texture(5)]],Field g5 [[texture(6)]],Field g6 [[texture(7)]],
    device uchar4* result [[buffer(0)]],constant Params &p [[buffer(1)]],uint2 id [[thread_position_in_grid]]){
    float2 res=float2(p.dim.xy),uv=(float2(id)+.5f)/res,scr=uv*2-1;
    float r=dot(scr,scr),t=p.misc.y;
    float3 col=accum.read(id).rgb/float(p.dim.z);
    float3 h0=g0.sample(linearClamp,uv).rgb;
    float3 h1=g1.sample(linearClamp,uv).rgb;
    float3 h2=g2.sample(linearClamp,uv).rgb;
    float3 h3=g3.sample(linearClamp,uv).rgb;
    float3 h4=g4.sample(linearClamp,uv).rgb;
    float3 h5=g5.sample(linearClamp,uv).rgb;
    float3 h6=g6.sample(linearClamp,uv).rgb;
    float3 soft=h0*.16f+h1*.17f+h2*.16f+h3*.16f+h4*.15f+h5*.12f+h6*.08f;
    float3 glow=max(soot,soft-.49f)*.083f;
    float3 veil=max(soot,h4-.58f)*.046f+max(soot,h5-.45f)*.061f+max(soot,h6-.44f)*.039f;
    float3 direct=col;
    col=.967f*col+.033f*soft+glow+veil*float3(1.07f,.956f,.86f);
    float rate=window(9.44f,14.68f,20.1f,22.3f,t);
    float expAdj=.884f+.183f*window(5.84f,7.87f,8.7f,10.74f,t)+.255f*window(12.01f,15.6f,19.96f,20.91f,t)+.762f*window(23.31f,24.69f,29.93f,32.53f,t);
    float vig=1-.103f*r-.019f*r*r-.075f*r*rate;
    col*=p.misc.x*expAdj*vig*float3(1.011f,1.005f,.984f);
    col=pow(film(col),float3(1.f/2.2f));
    col=mix(float3(.015f,.026f,.038f),col,.988f);
    float grain=(rnd(id.x+98103u*id.y+p.mode.x*193u)-.5f)*.010f;
    if(p.mode.y==1u)col=pow(film(direct),float3(.454545f));
    result[id.y*p.dim.x+id.x]=uchar4(uchar3(saturate(col+grain)*255+.5f),255);
}
