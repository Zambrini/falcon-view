#pragma once
#include "flight.hpp"
namespace avian {
constexpr V Y={0,1,0};
constexpr V X={1,0,0};
constexpr V Z={0,0,1};
inline void ellipsoid(Mesh &m,V center,V radii,V col,int segments=12,float taper=0) {
    int start=m.pt.size();
    for(int j=0;j<=segments;j++){
        float a=PI*(float(j)/segments-.5f),z=sinf(a);
        for(int i=0;i<segments;i++){
            float b=i*2*PI/segments;
            V n=v(cosf(b)*cosf(a),sinf(b)*cosf(a),z);
            V p=center+n*radii*v(1+taper*z,1+taper*z,1);
            m.add(p,norm(n/radii),rgb(col*(.89f+.09f*n.y)),20);
            if(j>0){
                int u=start+j*segments+i,v=start+j*segments+(i+1)%segments;
                m.quad(u-segments,v-segments,v,u);
            }
        }
    }
}
inline void gull(Mesh &m,float t,int id){
    uint32_t start=m.pt.size();
    Gull g=bird(t,id);
    V snow=v(1,.987f,.923f),mantle=v(.732f,.777f,.816f),black=v(.039f,.044f,.053f);
    ellipsoid(m,v(0,0,-.01f),v(.079f,.083f,.238f),snow,12,.18f);
    ellipsoid(m,v(0,.053f,-.048f),v(.07f,.042f,.178f),mantle,12,.18f);
    ellipsoid(m,v(0,.026f,.163f),v(.056f,.068f,.127f),snow,10);
    ellipsoid(m,v(0,.054f,.23f),v(.065f,.062f,.086f),snow,12);
    ellipsoid(m,v(0,.043f,.326f),v(.018f,.014f,.068f),v(.92f,.52f,.064f),8,-.38f);
    float f=g.flap;
    for(float side:{-1,1}){
        ellipsoid(m,v(side*.058f,.066f,.258f),v(.008f,.009f,.009f),black,6);
        float a=.216f+.793f*f+.084f*side*sinf(t*17+id);
        float b=-.141f+ .83f*bird(t-.038f,id).flap;
        V arm=v(side*cosf(a),sinf(a),0),hand=v(side*cosf(b),sinf(b),0);
        auto section=[&](float u,float c) {
            float r=u*.77f;
            V center=v(side*.043f,.018f,.042f);
            center+=arm*min(r,.334f)+hand*max(0.f,r-.334f);
            float leading=.102f*sinf(PI*u)-.124f*u*u+.021f*f;
            float chord=.206f*(1-.19f*u-.81f*powf(u,3.4f));
            float arch=.038f*sinf(PI*u)+.036f*(1-.9f*u)*sinf(PI*c);
            return center+Z*(leading-c*chord)+Y*(arch-.34f*c*chord*f);
        };
        int parts=19,width=6;int base=m.pt.size();
        for(int j=0;j<=parts;j++)for(int i=0;i<=width;i++){
            float u=float(j)/parts,c=float(i)/width;
            V p=section(u,c);
            V da=section(min(.999f,u+.014f),c)-section(max(.0f,u-.014f),c);
            V db=section(min(u,.991f),c+.018f)-section(min(u,.991f),c-.018f);
            V n=norm(cross(da,db))*side;
            V paint=lerp(lerp(snow,mantle,smooth(.07f,.25f,c)*smooth(.94f,.73f,c)),black,smooth(.72f,.81f,u+c*.075f));
            m.add(p,n,rgb(paint),20);
            if(j>0&&i>0){int k=base+j*(width+1)+i;m.quad(k-width-2,k-width-1,k,k-1);}
        }
        for(int j=0;j<19;j++){
            float u=(j+.5f)/19;
            V p=section(u,.51f),tip=section(min(1.f,u+.049f),1);
            tip+=hand*.018f-Z*(.022f+.016f*u);
            V e=norm((tip-p)),w=(u>.44f?hand:arm)*.026f;
            V n=norm(cross(w,e))*side;
            m.flat(p+w,p-w,tip,n,rgb(u>.67f?black:snow),20);
        }
    }
    for(int j=0;j<10;j++){
        float u=(j-4.5f)/4.5f;
        V tip=v(.105f*u,.025f,-.34f+.017f*u*u);
        V root=v(.031f*u,.012f,-.163f);
        V w=X*.014f;int base=m.pt.size();
        for(V p:{root-w,root+w,tip+w,tip-w})m.add(p,Y,rgb(snow*.91f),20);
        m.quad(base,base+1,base+2,base+3);
    }
    V r=norm(cross(Y,g.dir)),u=cross(g.dir,r);
    V right=r*cosf(g.bank)-u*sinf(g.bank),up=u*cosf(g.bank)+r*sinf(g.bank);
    auto orient=[&](V a){return a.x*right+a.y*up+a.z*g.dir;};
    for(uint32_t i=start;i<m.pt.size();i++){
        m.pt[i].p=g.pos+orient(m.pt[i].p)*g.size;
        m.pt[i].n=orient(m.pt[i].n);
    }
}
inline Mesh flock(float t) {
    Mesh m;
    if(t>4.8f&&t<22.4f)for(int i=0;i<gullCount;i++)gull(m,t,i);
    return m;
}
struct Wing {
    float time,sign,expose,beat,tuck;
    Wing(float t,float side):time(t),sign(side) {
        auto pulse=[&](float center,float width){return gauss((t-center)/width);};
        float left=side<0?1:0,right=1-left;
        float motion=.82f*sinf(t*2.19f+side*.71f)+.37f*sinf(t*4.47f+side*2.62f)+.17f*sinf(t*9.81f);
        float extend=0;
        if(t<6.8f) {
            extend=.24f+.13f*motion+.78f*left*pulse(.13f,1.27f)+.47f*right*pulse(2.73f,1.16f);
            extend+=.3f*pulse(4.44f,.65f)+.18f*(left-right)*sinf(1.5f*t);
            extend+=.53f*pulse(5.81f,.56f);
        }
        extend+=1.06f*band(8.76f,9.68f,10.09f,10.63f,t);
        extend+=.695f*band(18.65f,19.52f,20.05f,20.92f,t);
        extend+=.51f*right*pulse(21.4f,.62f)+.59f*left*pulse(23.6f,.86f);
        extend+=.49f*right*pulse(26.43f,.68f)+.41f*left*pulse(27.92f,.63f);
        extend+=.658f*band(28.23f,29.1f,30.23f,31.46f,t);
        extend+=.43f*band(31.04f,32.16f,34.12f,35.6f,t)+.37f*left*pulse(34.41f,1.45f);
        extend+=.56f*right*pulse(36.57f,1.12f)+.26f*pulse(36.71f,1.76f);
        expose=extend+(.07f*motion+.102f*side*sinf(t*1.7f))*smooth(.04f,.4f,extend);
        beat=.7f*band(3.69f,4.15f,4.61f,4.95f,t)*sinf(t*12.5f);
        beat+=.29f*pulse(19.84f,.56f)*sinf(t*13.7f);
        beat+=band(29.57f,30.42f,32.22f,33.18f,t)*sinf((t-30.21f)*13.75f+.24f*sinf(t*6));
        tuck=band(10.01f,10.67f,18.84f,19.58f,t);
    }
    V place(float s,float c,float thick,float noise=0)const{
        float flex=smooth(.36f,1,s);
        float chord=.146f*sqrtf(clamp(1-s*s*s,.02f,1))*(.94f+.11f*s);
        float flutter=.0022f*sinf(time*43+8*s+sign)+.0016f*sinf(time*67+13*s+sign*2.2f);
        float arch=.023f*sinf(c*3.14f);
        float x=.038f+.449f*s;
        float y=-.201f+(.029f+.149f*expose)*s+.039f*flex+arch-.026f*c;
        y+=s*(beat*.195f+flutter)+thick+.011f*sinf(s*5.2f);
        float z=-.023f+(.246f+.134f*expose)*powf(max(0.f,sinf(PI*(s*.78f+.047f))),.91f)-c*chord;
        z+=.046f*beat*s+.014f*cosf(2.97f*time+sign)*s;
        float elbow=clamp((s-.34f)*2.2f);
        float theta=tuck*(.89f+1.05f*elbow)+noise;
        z-=.19f*tuck;
        float xx=x*cosf(theta)+z*sinf(theta);
        float zz=z*cosf(theta)-x*sinf(theta);
        return v(sign*xx,y-.077f*tuck,zz);
    }
};
inline void feathers(Mesh &m,const Wing &wing){
    RNG random(wing.sign<0?33802u:81791u);
    // Cambered patagium. The feather layers overlap the trailing edge in order.
    uint32_t k0=m.pt.size();
    for(int j=0;j<=8;j++)for(int i=0;i<=44;i++){
        float s=.014f+.957f*i/44.f,c=.015f+.67f*j/8.f;
        V v0=wing.place(s,c,-.001f);
        V n=norm(cross(wing.place(s+.001f,c,0)-wing.place(s-.001f,c,0),wing.place(s,c+.004f,0)-wing.place(s,c-.004f,0)))*wing.sign;
        m.add(v0,n,rgb(c,.51f,.5f,s),30);
        if(i&&j){int p=k0+j*45+i;m.quad(p-46,p-45,p,p-1);}
    }
    auto quill=[&](float root,float end,float from,float to,float width,int layer,float offset){
        const int slices=19,across=8;
        float tone=random.r(),bend=random.u(-.008f,.012f),curl=random.u(-.0021f,.0012f);
        float span=std::max(.02f,end-root);
        float flare=from<.03f?.76f:.85f;
        int start=(int)m.pt.size();
        auto point=[&](float x,float y){
            float shape=powf(max(.002f,sinf(PI*x)),layer==32?.52f:.357f)*(.86f+.32f*x);
            float edge=clamp((fabsf(y)-.8f)*5);
            float fray=.057f*edge*sinf((tone+x)*62);
            float dw=y*(shape+fray)*width*(y>0?flare:1.1f);
            float s=lerp(root,end,x)+dw+bend*sinf(PI*x);
            float c=lerp(from,to,x)-dw*(span*8.7f+.44f);
            float ridge=.0024f*(1-y*y)*shape+.0011f*sinf(PI*x)+curl*x;
            float lift=offset+ridge+.0018f*(.55f-y*.5f);
            float shake=(sinf(wing.time*41.f+tone*9.f)+.38f*sinf(wing.time*78.f+tone*4.f))*x*x;
            lift+=shake*(layer==32?.00124f:.00034f);
            return wing.place(s,c,lift);
        };
        for(int j=0;j<=slices;j++)for(int i=0;i<=across;i++){
            float x=.001f+.998f*j/slices,y=2.f*i/across-1;
            V n=norm(cross(point(x+.0006f,y)-point(x-.0006f,y),point(x,y+.01f)-point(x,y-.01f)));
            if(n.y<0)n=-n;
            m.add(point(x,y),n,rgb(x,y*.5f+.5f,tone,clamp(lerp(root,end,x))),layer);
            if(i&&j){
                int a=start+j*(across+1)+i;
                m.quad(a-across-2,a-across-1,a,a-1);
            }
        }
    };
    for(int i=0;i<24;i++) {
        float a=i/23.f,k=smooth(.46f,1,a);
        float root=.04f+.52f*a+.1f*k;
        quill(root,min(.998f,root+.072f+.27f*k),.19f,.91f+.11f*sinf(PI*a)+.032f*random.s(),.037f+.008f*k,32,.0013f);
    }
    for(int row=0;row<4;row++) {
        int count=28+row*7;
        float spacing=.80f/count;
        for(int i=0;i<count;i++){
            float a=.018f+(i+.41f*(row%2))*spacing;
            float root=max(.004f,a+random.u(-.09f,.09f)*spacing);
            float sweep=(.045f+.068f*a)*(1-.174f*row);
            float c0=.083f-.031f*row;
            float c1=.785f-.191f*row+.037f*random.s();
            quill(root,root+sweep,c0,c1,spacing*.93f,31,.0046f+.0021f*row);
        }
    }
}
inline Mesh wings(float t){
    Mesh m;
    if((t>6.8f&&t<8.87f)||(t>10.75f&&t<18.76f))return m;
    for(float side:{-1.f,1.f}){
        Wing wing(t,side);
        if(wing.expose>.025f||wing.beat>.04f)feathers(m,wing);
    }
    return m;
}
}
