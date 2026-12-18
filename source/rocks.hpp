#pragma once
#include "grove.hpp"
namespace alpine {
// Granite broken along planar joints, with more rounding on river-worn rocks.
inline Mesh stone(uint32_t seed,int res,bool cliff){
    RNG r(seed);
    Mesh m;
    V cuts[18];
    int nplanes=cliff?7:17;
    for(int i=0;i<nplanes;i++){
        V n=norm(r.ball());
        if(cliff && i<5){n.y*=.24f;n=norm(n);}
        cuts[i]=n/r.u(.69f,1.20f);
    }
    float exponent=cliff?r.u(4.8f,13):r.u(2.2f,5.6f);
    float s=r.u(0,100),grit=r.u(.072f,.18f);
    float twist=r.s()*.26f,lean=r.s()*(cliff?.34f:.11f);
    auto deform=[&](V d){
        V q=norm(d);
        float h=powf(powf(fabsf(q.x),exponent)+powf(fabsf(q.y),exponent)+powf(fabsf(q.z),exponent),1/exponent);
        for(int i=0;i<nplanes;i++)h=max(h,dot(q,cuts[i]));
        q/=h;
        float a=1.42f*q.x+.94f*q.z+s,b=q.y*1.13f-q.z*.413f+s;
        float stripe=cliff?.04f*simplex(q.y*7+s,.7f*q.z+.4f*q.x):0;
        float chip=grit*fbm(a,b,4)+stripe;
        q.x+=twist*q.z+lean*q.y;
        q.y+=.124f*twist*q.z;
        q.z+=.48f*lean*q.y;
        q*=1+chip;
        return q;
    };
    for(int face=0;face<6;face++) {
        V normFace=v(0,0,0);
        normFace[face%3]=(face<3?1:-1);
        V x=face%3==0?v(0,0,-1):v(1,0,0),y=cross(normFace,x);
        int k=m.pt.size();
        for(int j=0;j<=res;j++)for(int i=0;i<=res;i++){
            V a=normFace+x*(2.f*i/res-1)+y*(2.f*j/res-1);
            V p=deform(a);
            float d=.84f/res;
            V n=norm(cross(deform(a+d*x)-deform(a-d*x),deform(a+d*y)-deform(a-d*y)));
            m.add(p,n,rgb(.97f,.97f,.97f),cliff?5:1);
            if(i>0&&j>0){
                int b=k+i+(res+1)*j;
                m.quad(b-res-2,b-res-1,b,b-1);
            }
        }
    }
    return m;
}
// Static features of the current. The shader advects foam over these wakes.
struct WakeField {
    static constexpr int scale=6,width=256*scale,depth=1280*scale;
    vector<uint32_t> value;
    WakeField():value(width*depth){}
    inline void wake(float x,float z,float r,float power) {
        bool shoal=power<0;
        power=fabsf(power);
        float eddy=sinf(x*89.61f+z*711.2f);
        float dir=(glenX(z+1)-glenX(z-1))*.5f;
        float reach=1.9f+5*r;
        int x0=max(0,int((x-reach+128)*scale)),x1=min(width,int((x+reach+128)*scale));
        int z0=max(0,int((z-1.5f*r-1+430)*scale)),z1=min(depth,int((z+reach*1.56f+430)*scale));
        for(int j=z0;j<z1;j++){
            float dz=(j+.5f)/scale-430-z;
            float s=dz/(r+.12f);
            for(int i=x0;i<x1;i++){
                float dx=(i+.5f)/scale-128-x-dir*dz;
                float q=dx/(r+.1f);
                float crosswind=q+.08f*s*eddy+.17f*sinf(s*.72f+eddy*6)+.12f*simplex(x+q*.69f,z+s*.65f);
                float along=s+q*eddy*.38f;
                float d=sqrtf(along*along+crosswind*crosswind);
                float white=gauss((d-.88f)/.27f)*.64f;
                white+=.46f*gauss((along+.80f)/.47f)*gauss(1.05f*crosswind);
                float wake=smooth(-.01f,.9f,along)*expf(-.24f*max(0.f,along-.91f));
                float ridge=fabsf(crosswind)-(.7f+.11f*along);
                white+=wake*(.73f*gauss(.96f*crosswind)+.43f*gauss(ridge*2.3f));
                float crest=gauss((d-.79f)*1.19f)+wake*gauss(ridge*.86f);
                if(shoal) {
                    float w=gauss(crosswind*1.17f)*smooth(-.72f,.4f,along)*expf(-max(0.f,along-.43f)*.36f);
                    white=w*1.13f;
                    crest=w+gauss(crosswind*1.36f)*gauss((along+.2f)*1.32f);
                }
                float push=.5f+.48f*crosswind*gauss(.78f*crosswind)*gauss(.62f*along);
                uint32_t &b=value[j*width+i];
                float a=(b&255)/255.f,c=((b>>8)&255)/255.f;
                float swirl=a>crest*power?float((b>>16)&255)/255.f:push;
                b=rgb(max(a,power*crest),max(c,power*white),swirl,1);
            }
        }
    }
};
inline void scree(World &w,const Land& land,WakeField &map,float detail) {
    RNG r(993710);
    int boulder[3][13],crag[13];
    double start=now();
    for(int i=0;i<13;i++){
        uint32_t seed=98332+i*18721;
        boulder[0][i]=w.addMesh(stone(seed,12,false));boulder[1][i]=w.addMesh(stone(seed,6,false));
        boulder[2][i]=w.addMesh(stone(seed,2,false));
        crag[i]=w.addMesh(stone(7141+seed,18,true));
    }
    auto scatter=[&](V p,float a,float b,float c){
        V hue=lerp(v(.71f,.72f,.76f),v(1,.924f,.807f),r.r());
        int lod=a>1.15f?0:a>.35f?1:2;
        w.place(boulder[lod][r.i(13)],p,v(a,b,c),2*PI*r.r(),rgb(hue*r.u(.63f,1.07f)),2);
        if(p.y<.58f*b+.13f&&p.y+b>-.28f&&a>.23f)
            map.wake(p.x,p.z,fminf(4.8f,(a+c)*.47f),clamp(.84f+(.28f+r.s()*.05f)*p.y/b,.36f,.99f));
    };
    // Exposed bedrock, broken promontories, and talus aprons.
    for(int j=0;j<2600;j++){
        int side=r.i(2)?1:-1;
        float z=r.u(-392,805);
        float depth=r.u(1,3);
        float d=halfWidth(z)+depth*depth*4.02f;
        float x=glenX(z)+side*d;
        V n;float y=land.at(x,z,&n);
        if(n.y>.71f||y<4)continue;
        float size=r.u(1.5f,7.6f);
        float sy=r.u(1.1f,2.35f)*size;
        int id=w.place(crag[r.i(13)],v(x,y-.34f*sy,z),v(size,sy,size*r.u(.62f,1.7f)),r.u(-.69f,.69f),rgb(v(.83f,.846f,.799f)*r.u(.64f,1.17f)),2);
        w.obj[id].y+=sy*v(-.09f,0,.13f);
    }
    for(int side:{-1,1}){
        for(float z=296;z<710;z+=r.u(1.6f,6.83f)){
            float bank=halfWidth(z),cx=glenX(z),turn=atanf((glenX(z+2)-glenX(z-2))*.25f);
            float highest=land.at(cx+side*(bank+19),z);
            if(highest<13)continue;
            float radius=r.u(4.3f,11.f),gap=r.u(-.5f,9);
            float x=cx+side*(bank+gap+.8f*radius);
            float tall=highest*r.u(.43f,1.07f);
            if(z>627&&side==1)tall*=smooth(721,615,z);
            if(tall<4)continue;
            float y=-5;
            while(y<tall){
                float t=min(tall-y,r.u(14.f,51.f));
                if(t<2.4f)break;
                float c=r.u(.55f,.98f);
                V hue=v(.87f,.906f,.937f)*c;
                float rad=radius*r.u(.74f,1.12f);
                int id=w.place(crag[r.i(13)],v(x,y+.47f*t,z),v(rad,t*.69f,rad*r.u(.57f,1.41f)),turn+r.u(-.47f,.47f),rgb(hue),2);
                w.obj[id].y+=v(.065f,0,.13f)*t;
                y+=t;
                x+=side*r.u(-1,4.8f);
            }
        }
    }
    for(int j=0;j<22300;j++){
        float z=r.u(-440,783);
        float dis=halfWidth(z)+r.u(-3.6f,14);
        float x=glenX(z)+(j%2?dis:-dis),h=land.at(x,z);
        if(h<-1.54f||h>24)continue;
        float a=.115f+powf(r.r(),4.6f)*1.29f;
        float k=.5f+.5f*simplex(x*.169f,z*.109f);
        a*=.7f+k;
        if(h<-.91f*a)continue;
        scatter(v(x,h-.21f*a,z),a,r.u(.43f,1.03f)*a,r.u(.66f,1.49f)*a);
        for(int i=0;i<(detail>1.45f?1:4);i++){
            float xx=x+r.s()*2*a,zz=z+r.s()*2*a;
            float rad=r.u(.044f,.33f)*a,hh=land.at(xx,zz);
            if(hh>-.6f*rad)scatter(v(xx,hh,zz),rad,.69f*rad,1.16f*rad);
        }
    }
    struct Break{float z,x,width,height;};
    Break bars[]={{-305,-11,4.1f,1.2f},{-231,10,3.3f,1.3f},{-222,-15,5.6f,1.8f},
        {-193,14.8f,2.8f,1.2f},{-172,-8,3.8f,1.58f},{-161,-14,3.1f,2.1f},{-128,11,4.7f,2.4f},
        {-90,-3.2f,2.2f,.63f},{-18,19,5.2f,2.3f},{18,-11,4.6f,1.56f},{31,-19,5.5f,2.7f},
        {73,14,3.8f,2.2f},{106,12.8f,4.2f,2.8f},{131,-8.9f,4.6f,3.1f},
        {175,7.2f,3.6f,1.93f},{193,-8.7f,3.1f,.71f},{229,14,5.3f,2.1f},{248,11,4.2f,2.3f},
        {263,-4,3.6f,1.47f},{277,-13,4.7f,1.97f},{285,6.7f,3.67f,2.17f},{299,-2.9f,2.7f,.68f},
        {336,10,6.1f,2.7f},{382,-7.4f,4.3f,1.7f},{403,10,3.3f,1.74f},{436,-9,4.9f,2.52f},
        {475,10,3.4f,1.44f},{498,-8,4.7f,2.3f},{524,6.8f,2.5f,2.09f},{571,7.7f,3.71f,1.3f},{649,-12,4.1f,2.6f}};
    for(Break a:bars){
        float x=glenX(a.z)+a.x;
        scatter(v(x,-.21f*a.height,a.z),a.width,1.32f*a.height,.86f*a.width);
        for(int j=0;j<31;j++){
            float dx=r.bell()*.81f*a.width,z=a.z+r.bell()*1.31f*a.width;
            float scale=r.u(.09f,.52f);
            float y=a.height*scale*r.u(.56f,1.42f);
            if(fabsf(x+dx-glenX(z))<5.2f&&z>0&&z<640&&fabsf(z-278)>26)y*=.22f;
            scatter(v(x+dx,-r.u(.07f,1.14f)*y,z),scale*a.width,y,r.u(.74f,1.32f)*scale*a.width);
        }
    }
    for(float center:{-235.f,-161.f,-85.f,92.f,182.f,277.f,296.f,391.f,490.f,555.f}){
        for(int j=0;j<111;j++){
            float z=center+r.bell()*8.5f;
            float x=glenX(z)+r.s()*halfWidth(z)*.81f;
            map.wake(x,z,r.u(.24f,1.61f),-r.u(.4f,.99f));
        }
    }
    fprintf(stderr,"granite and currents %.2fs, total %zu instances\n",now()-start,w.obj.size());
}
}
