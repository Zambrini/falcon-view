typedef primitive_acceleration_structure Moving;
typedef intersection_result<triangle_data> MotionHit;
struct MotionData {
    device const Vertex* pt;
    device const Face* face;
};
inline MotionHit intersectMoving(Moving scene,float3 o,float3 d,float minD,float maxD){
    intersector<triangle_data> trace;
    trace.assume_geometry_type(geometry_type::triangle);
    trace.force_opacity(forced_opacity::opaque);
    return trace.intersect(ray(o,d,minD,maxD),scene);
}
inline Surface animal(MotionData mesh,MotionHit hit,float3 p){
    Face f=mesh.face[hit.primitive_id];
    Vertex a=mesh.pt[f.a],b=mesh.pt[f.b],c=mesh.pt[f.c];
    float3 w=float3(1-hit.triangle_barycentric_coord.x-hit.triangle_barycentric_coord.y,hit.triangle_barycentric_coord);
    float3 n=normalize(w.x*float3(a.n)+w.y*float3(b.n)+w.z*float3(c.n));
    float3 gn=normalize(cross(float3(b.p)-float3(a.p),float3(c.p)-float3(a.p)));
    float4 col=w.x*color(a.tint)+w.y*color(b.tint)+w.z*color(c.tint);
    return {p,n,gn,col,a.kind};
}
inline float3 litBird(Moving flock,MotionData mesh,MotionHit hit,float3 o,float3 rd,float3 sun){
    Surface s=animal(mesh,hit,o+hit.distance*rd);
    float3 n=s.n;
    float l=dot(n,sun);
    float diffuse=.33f+.7f*abs(l);
    float shadow=intersectMoving(flock,s.p+sun*.004f,sun,.002f,1.7f).type==intersection_type::none?1.f:.38f;
    float rim=pow(1-saturate(abs(dot(n,rd))),3.f);
    return s.tint.rgb*(dome*1.44f+solar*(diffuse*shadow+.16f*rim))+.015f*rim;
}
inline float3 pinion(Moving wings,MotionData mesh,MotionHit hit,Field field2,float3 o,float3 d,float3 sun,float t,uint seed) {
    Surface feather=animal(mesh,hit,o+hit.distance*d);
    float3 n=feather.n;
    if(dot(n,d)>0)n=-n;
    float u=feather.tint.x,v=feather.tint.y*2-1,variation=feather.tint.z,span=feather.tint.w;
    float r=abs(v);
    bool primary=feather.kind==32;
    float whisker=u-.159f*r-.038f*r*r;
    float4 grain=field(field2,float2(whisker*13.f+variation,.47f*v));
    float strand=noise(field2,float2(whisker*(primary?176:84),v*1.8f)+variation);
    float stripes=.5f+.5f*cos(2*PI*(u*(primary?5.4f:2.61f)+.24f*v+.226f*variation+.16f*grain.g));
    float bands=sstep(.42f,.87f,stripes)*sstep(.041f,.84f,r)*sstep(.92f,.64f,u);
    float tip=sstep(.815f,.993f,u);
    float border=sstep(.63f,.974f,r);
    float shaft=1-sstep(.012f,.048f+.06f*(1-u),r);
    float frost=sstep(.913f,.994f,u+.022f*(grain.b-.5f));
    float3 slate=mix(float3(.024f,.036f,.056f),float3(.114f,.151f,.222f),.42f*variation+.24f*(1-span));
    float3 dark=float3(.043f,.046f,.053f);
    float3 color=primary?dark:slate;
    color*=.81f+.23f*strand+.37f*grain.g;
    color=mix(color,float3(.23f,.237f,.242f),bands*(primary?.50f:.36f));
    color*=1-.37f*tip;
    color=mix(color,float3(.184f,.187f,.178f),shaft*.79f);
    color+=float3(.097f,.086f,.064f)*(.27f*border+.73f*frost);
    float lip=saturate(.72f*tip+.3f*border);
    if(feather.kind==30)color=slate*.46f;
    float3 lightRay=normalize(sun+.023f*(rand3(seed+11)-.5f));
    bool shadow=intersectMoving(wings,feather.p+n*.0002f,lightRay,.0003f,.68f).type!=intersection_type::none;
    float key=(.27f+.73f*abs(dot(n,sun)))*(shadow?.134f:.857f);
    float rim=pow(1-saturate(-dot(n,d)),3.f);
    float warmth=.23f*lip*(shadow?.02f:.9f)*saturate(sun.z);
    float env=1-.39f*window(23.2f,24.35f,30.7f,31.98f,t);
    float sheen=pow(saturate(dot(n,normalize(sun-d))),12.f);
    float3 iridescence=float3(.022f,.047f,.085f)*rim;
    return (color*(dome*.81f+solar*(.55f*key+warmth))+iridescence+solar*(.09f*sheen*key+.007f*rim))*env;
}
