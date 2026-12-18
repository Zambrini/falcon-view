#pragma once
#include "land.hpp"
namespace alpine {
constexpr V up={0,1,0};
inline V heading(float angle){return v(cosf(angle),0,sinf(angle));}
inline void limb(Mesh &m,V a,V b,float wa,float wb,int sides,V tint,uint32_t kind=2){
    V dir=norm(b-a);
    V x=norm(cross(dir,fabsf(dir.y)<.88f?up:v(1,0,0))),z=cross(x,dir);
    int start=m.pt.size();
    for(int i=0;i<sides;i++){
        float a1=2*PI*i/sides;
        V n=x*sinf(a1)+z*cosf(a1);
        m.add(a+n*wa,n,rgb(tint),kind);m.add(b+n*wb,n,rgb(tint),kind);
    }
    for(int i=0;i<sides;i++){
        int j=start+2*i,k=start+2*((i+1)%sides);
        m.quad(j,j+1,k+1,k);
    }
}
inline Mesh fir(int seed,int lod){
    RNG r(seed);Mesh m;
    float wide=r.u(.123f,.204f);
    float bald=r.u(.08f,.29f),umbrella=r.u(.89f,1.36f),lift=r.u(-.38f,.09f),lopsided=r.u(.02f,.18f);
    V stem=heading(r.u(0,PI*2))*r.u(.001f,.06f);
    auto trunk=[&](float h){return h*up+h*h*stem;};
    float hue=r.u(0,1);
    V bark=lerp(v(.21f,.155f,.108f),v(.39f,.327f,.27f),hue);
    float rad=r.u(.007f,.0165f);
    int numSeg=lod==0?6:lod==1?4:1;
    for(int i=0;i<numSeg;i++){
        float a=lerp(-.066f,1,float(i)/numSeg),b=lerp(-.066f,1,float(i+1)/numSeg);
        limb(m,trunk(a),trunk(b),rad*(1.035f-a),rad*(1.035f-b),lod==0?7:lod==1?5:3,bark);
    }
    if(lod==0)for(int i=0;i<45;i++){
        float h=r.u(.055f,bald+.06f); V start=trunk(h);
        V d=heading(r.u(0,2*PI))*r.u(.018f,wide*.85f);
        limb(m,start,start+d+up*r.u(-.046f,.012f),rad*.164f,.00034f,3,bark*.6f);
    }
    int num=lod==0?r.i(49)+138:lod==1?103:60;
    float ph=r.u(0,6.28f);
    float depth=r.u(.71f,.96f);
    for(int i=0;i<num;i++){
        float v0=(i+r.r()*.89f)/num;
        float y=lerp(bald,.997f,v0);
        V root=trunk(y);
        ph+=2.4f+r.u(-.13f,.13f);
        V dir=heading(ph),side=cross(up,dir);
        float width=wide*powf(1.014f-v0,depth)*lerp(.84f,1.f,smooth(0,.16f,v0))*r.u(.62f,1.16f)*(1+lopsided*sinf(ph));
        float droop=lift+v0*.426f+r.u(-.26f,.11f);
        float shear=r.s()*.22f;
        auto branch=[&](float t){return root+width*(dir*t+side*(shear*t*t)+up*(droop*t+.27f*t*t*t-.26f*t*(1-t)));};
        V tip=branch(1);
        float bright=r.u(.69f,1.17f)*(.75f+.28f*y);
        V hue=v(1,r.u(.96f,1.18f),r.u(.87f,1.17f))*bright;
        uint32_t col=rgb(hue,.52f+.46f*y);
        if(lod<2) {
            if(lod==0)limb(m,root,branch(.69f),width*.024f,.00055f,3,bark*.68f);
            float rad=width*(lod==0?.098f:.243f);
            V norm1=norm(.72f*dir+up);
            m.flat(root-side*rad,root+side*rad,tip,norm1,col,3);
            m.flat(root-up*rad*1.17f,root+up*rad*.54f,tip,norm1,col,3);
            int sprays=lod==0?22:6;
            for(int j=0;j<sprays;j++){
                float u=(j+r.r()*.82f)/sprays;
                V center=branch(u);
                float sign=(j%2==0?1:-1);
                V turn=side*sign;
                float spread=width*(1-.79f*u)*umbrella*r.u(.79f,1.22f);
                float l=lod==0?.34f:.45f;
                V to=center+spread*(turn*l+dir*r.u(.16f,.41f)+up*r.u(-.29f,.08f));
                V n1=norm(dir*.68f+turn*.57f+up*r.u(.24f,1.55f));
                float tw=spread*(lod==0?.088f:.233f);
                V sideways=dir*tw;
                uint32_t col1=rgb(hue*r.u(.64f,1.23f),.46f+.4f*y+.13f*u);
                m.flat(center-sideways,center+sideways,to,n1,col1,3);
                m.flat(center+up*tw,center-up*tw,to,n1,col1,3);
                if(lod==0)for(int f=0;f<3;f++){
                    V sprig=lerp(center,to,r.u(.18f,.87f));
                    V reach=to-sprig+spread*(dir*r.s()*.17f+up*r.u(-.22f,.116f));
                    V e=r.ball()*(tw*.71f);
                    V face=norm(n1+r.ball()*.64f);
                    m.flat(sprig-e,sprig+e,sprig+reach,face,rgb(hue*r.u(.83f,1.35f),.54f+.46f*y),3);
                }
            }
        } else {
            V middle=lerp(tip,root,.67f);
            V n=norm(dir+.6f*up);
            float thick=width*.39f+.011f;
            m.flat(middle-side*thick,middle+side*thick,tip,n,col,3);
            m.flat(middle-up*thick*1.24f,middle+up*thick*.87f,tip,n,col,3);
            m.flat(root+up*thick,middle-side*thick*.76f,tip-up*.006f,n,col,3);
        }
    }
    return m;
}
inline Mesh alder(int seed,int lod) {
    RNG r(seed);Mesh m;
    V bark=v(.28f,.21f,.124f);
    for(int a=0;a<7;a++){
        V start=v(0,-.045f,0),d=heading(2.4f*a+.16f*r.s());
        V end=up*(a==0?.91f:r.u(.38f,.82f))+d*(a==0?.03f:r.u(.14f,.48f));
        V c=lerp(start,end,.6f)+.074f*r.ball();
        limb(m,start,c,.021f,.009f,4,bark);
        limb(m,c,end,.009f,.004f,3,bark);
        for(int j=0;j<9;j++){
            V b=lerp(c,end,r.r()),to=b+v(0,r.u(.01f,.24f),0)+r.ball()*.16f;
            limb(m,b,to,.007f,.002f,3,bark);
            float hi=r.u(.64f,1.21f);
            for(int k=0;k<(lod==0?55:7);k++){
                V p=to+.136f*r.ball(),n=norm((p-to)+.08f*up);
                float w=lod==0?r.u(.02f,.036f):.11f;
                V l=r.ball()*w,h=cross(n,l)*.87f;
                V col=v(.85f,1,r.u(.7f,1.2f))*r.u(.58f,1.13f)*hi;
                if(lod==1) m.flat(p+l,p+h-l,p-h-l,n,rgb(col,.72f+.28f*p.y),4);
                else {
                    // Fold two elliptical halves back from a slightly curved midrib.
                    V across=norm(h),along=cross(across,n);
                    V s=.695f*w*across;
                    V axis=w*along;
                    V bend=.29f*w*n;
                    float ai=.63f+.34f*p.y;
                    uint32_t a=m.add(p-axis,n,rgb(.77f*col,ai),4);
                    m.add(p,n,rgb(1.08f*col,ai),4);
                    m.add(p+axis*1.2f-bend,n,rgb(1.2f*col,ai),4);
                    for(float side:{-1.f,1.f}){
                        V normal=norm(n+side*.38f*across);
                        uint32_t u=m.add(p+s*side-axis*.47f-bend,normal,rgb(.91f*col,ai),4);
                        m.add(p+s*side*.83f+axis*.48f-bend,normal,rgb(col,ai),4);
                        m.face(a,u,a+1);m.face(u,u+1,a+1);m.face(a+1,u+1,a+2);
                    }
                }
            }
        }
    }
    return m;
}
inline void woods(World &world,const Land &land,float quality) {
    double start=now();
    int spruce[3][10],bush[2][5];
    for(int i=0;i<3;i++)for(int j=0;j<10;j++)spruce[i][j]=world.addMesh(fir(971*17*j+813,i));
    for(int i=0;i<2;i++)for(int j=0;j<5;j++)bush[i][j]=world.addMesh(alder(4713*j+721,i));
    RNG r(711234u);
    int counts[3]={0,0,0},leaf=0;
    for(int j=-162;j<=494;j++){
        for(int i=-301;i<=301;i++){
            float z=(j+r.u(-.45f,.45f))*3.72f;
            float x=(i+r.u(-.45f,.45f))*3.72f;
            V n;float h=land.at(x,z,&n);
            if(h<1.05f||h>652) continue;
            float dis=fabsf(x-glenX(z));
            float soil=fbm(x*.0127f+9,z*.013f,4)+.37f*fbm(x*.057f,z*.061f,3);
            float outcrop=smooth(.41f,.76f,n.y+.19f*soil);
            float grow=smooth(605,359,h+66*soil);
            float density=clamp(.76f+.63f*soil,.06f,1.f)*grow*outcrop*smooth(1,3.6f,h);
            if(r.r()>density)continue;
            float altitude=clamp(.69f+soil*.19f+.09f*r.bell()+.17f*grow);
            float height=(.6f+.4f*outcrop)*r.u(9.4f,24.f)*altitude*(.76f+.26f*grow);
            if(r.r()<.16f)height*=r.u(.3f,.7f);
            float width=height*r.u(.78f,1.21f);
            float nearest=hypotf(hypotf(dis,max(max(0.f,-z-248),z-826)),h*.62f);
            int lod=nearest<118?0:nearest<429?1:2;
            if(quality>1.4f && nearest>48)lod=min(2,lod+1);
            float gold=smooth(.36f,.77f,fbm(9+x/69,z/58,2)+.14f*r.bell()-.14f);
            V tint=lerp(v(.171f,.285f,.203f),v(.29f,.369f,.15f),r.r());
            tint=lerp(tint,v(.97f,.626f,.166f),gold);
            float value=r.u(.56f,1.24f)*(.92f+.21f*soil);
            int id=world.place(spruce[lod][r.i(10)],v(x,h-.15f,z),v(width,height,width),r.r()*2*PI,rgb(value*tint),4);
            auto &tr=world.obj[id];
            tr.y+=height*(.068f*n*V{1,0,1}+.037f*r.ball());
            counts[lod]++;
        }
    }
    for(int j=0;j<47800;j++){
        float z=r.u(-404,839),d=halfWidth(z)+r.u(-5,48),x=glenX(z)+d*(j%2?-1:1);
        V n;float h=land.at(x,z,&n);
        if(h<.24f||n.y<.57f||h>150)continue;
        float soil=fbm(x*.081f,z*.052f,4);
        if(soil+.23f*r.s()<.27f)continue;
        float size=r.u(.49f,3.4f)*(.6f+.56f*soil);
        V tint=lerp(v(.28f,.423f,.086f),v(.785f,.594f,.154f),smooth(.35f,.79f,simplex(x*.048f,z*.039f)+.26f*r.s()));
        world.place(bush[(d>51||z<-279)?1:0][r.i(5)],v(x,h-.05f,z),v(size,size*r.u(.69f,1.41f),size),r.r()*2*PI,rgb(tint*r.u(.7f,1.13f)),4);
        leaf++;
    }
    // Extend the forest up the far shore, with sparse stands on rock.
    for(int j=0;j<172000;j++){
        float x=r.u(-1690,1570),z=r.u(950,3080);
        if(fabsf(x)<1123 && z<1840) continue;
        V n;float h=land.at(x,z,&n);
        if(h>591||h<2||n.y<.51f) continue;
        float patch=fbm(x*.008f,z*.009f,4);
        float growth=smooth(556,303,h+85*patch)*smooth(.52f,.91f,n.y+.22f*patch);
        if(r.r()>growth*(.72f+.62f*patch))continue;
        float height=r.u(8.f,22.f)*(.67f+.33f*growth);
        float wide=height*r.u(1,1.43f);
        auto tint=lerp(v(.154f,.286f,.213f),v(.336f,.391f,.152f),r.r());
        world.place(spruce[2][r.i(10)],v(x,h-.48f,z),v(wide,height,wide),r.r()*6.28f,rgb(r.u(.58f,1.21f)*tint),4);
        counts[2]++;
    }
    fprintf(stderr,"conifers %d/%d/%d, undergrowth %d in %.2fs\n",counts[0],counts[1],counts[2],leaf,now()-start);
}
}
