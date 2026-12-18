#pragma once
#include "flight.hpp"
namespace alpine {
inline float glenX(float z) {
    return (channel(clamp(z,-820,1250))+157*smooth(875,1450,z)
        +29*sinf(z*.013f)*smooth(760,956,z))*band(-1400,-820,1590,2350,z);
}
inline float halfWidth(float z) {
    float w=breadth(clamp(z,-820,735));
    w+=223*band(738,1110,1280,1780,z)+42*sinf(z*.018f)*band(812,1030,1310,1640,z);
    return w;
}
inline float peak(float x,float z,float ax,float az,float h,float slope,float f) {
    float a=(x-ax),b=(z-az)*f;
    float r=max(fabsf(a),fabsf(b))+.33f*min(fabsf(a),fabsf(b));
    return h-slope*r;
}
inline float horn(float x,float z,float cx,float cz,float top,float steepness,float skew) {
    float a=x-cx,b=(z-cz)*skew;
    float r=sqrtf(a*a+b*b);
    float phi=atan2f(b,a);
    float major=1+.16f*cosf(phi*3+1.12f)+.11f*sinf(phi*5-1.7f)-.084f*cosf(phi*8+.3f);
    float flank=fabsf(simplex(a/(r+46)*4.2f,b/(r+46)*4.2f))-.3f;
    float edge=1+.23f*flank-.061f*cosf(phi*15)+.033f*sinf(phi*24);
    return top-steepness*r*major*edge;
}
inline float relief(float x,float z,float pixel) {
    float dx=x-glenX(z);
    float dis=fabsf(dx);
    float side=dx<0?-1:1;
    float shore=dis-halfWidth(z)-3.8f*fbm(z*.016f+73*side,13,4)-2.4f*fbm(x*.047f,z*.04f,3);
    float shoreNoise=47.f*fbm(x*.0036f,z*.0049f,5)+11.f*fbm(x*.034f,z*.031f,3);
    shore+=shoreNoise*band(785,969,1660,1750,z)+max(0.f,z-1740)*.72f;
    if(z>875 && z<1510){
        float islet=55-sqrtf(sq(x-94.f+.28f*(z-1230.f))+sq((z-1230.f)*.61f))-.38f*shoreNoise;
        shore=smax(shore,islet,4.f);
    }
    float valley=dis+max(0.f,z-1630)*.48f+max(0.f,-z-970)*.79f;
    float ripple=fbm(x*.17f,z*.18f,3);
    float bed=-6.7f+1.42f*fbm(x/18,z/28,4)+.68f*ripple+3.3f*gauss((z-268)/35)+3*gauss((z+175)/32);
    bed=smax(bed,.35f*shore+.24f*ripple,1.1f);
    if(shore<-.9f && z<1850 && z>-970) return bed;
    // A faulted granite range. Domain warping ties the broken ridges together at different scales.
    float xx=x+62*fbm(x*.00107f,z*.0012f,4)+6*fbm(x*.005f+7,z*.005f,3);
    float zz=z+69*fbm(x*.0013f+41,z*.0014f,4)+5*fbm(x*.005f,z*.006f+43,3);
    float fine=.95f*simplex(xx*.008f,zz*.008f);
    float ax=xx*.00047f,az=zz*.00047f;
    float sum=0,amp=1,wt=1;float lith=0;
    for(int i=0;i<10;i++) {
        float h=simplex(ax,az);
        float k=1-fabsf(h); k=k*k;
        sum+=k*amp*wt;
        wt=clamp(k*1.51f,.41f,1.f);
        if(i>=3) lith+=amp*(.5f-fabsf(h))*1.6f;
        float xo=ax;ax=1.825f*ax-.87f*az+7.12f;az=.87f*xo+1.825f*az-31.62f;
        amp*=.456f;
        if(amp*1200<pixel*.28f) break;
    }
    float crest=378+421*sum+321*fbm(xx*.000395f,zz*.00039f,3)+804*smooth(1950,10300,valley);
    crest+=85*simplex(xx*.002f+3,zz*.002f);
    float hero=peak(xx,zz,1090,-626,893,1.22f,.92f);
    hero=smax(hero,peak(xx,zz,2360,412,1040,1.02f,.9f),106);
    hero=smax(hero,peak(xx,zz,1270,829,712,1.11f,1.21f),101);
    hero=smax(hero,peak(xx,zz,-1280,158,1065,1.05f,.98f),130);
    hero=smax(hero,peak(xx,zz,-1680,2140,2010,1.02f,1.02f),120);
    hero=smax(hero,peak(xx,zz,1250,3900,1350,1.02f,1),170);
    if(x>250 && x<1770 && z>-1500 && z<420){
        float spike=horn(lerp(x,xx,.48f),lerp(z,zz,.48f),935,-538,1205,1.29f,1.03f);
        spike-=75*gauss((xx-650)/175)*gauss((zz+460)/152);
        hero=smax(hero,spike,33);
    }
    if(z>1870) {
        hero=smax(hero,horn(xx,zz,1350,4010,1720,.97f,.94f),72);
        hero=smax(hero,peak(xx,zz,-300,3140,1340,1.03f,.89f),112);
        hero=smax(hero,peak(xx,zz,2030,2800,1230,1.37f,.94f),93);
    }
    hero+=lith*347+14*fine+21*simplex(xx/108,zz/138)-32*fabsf(simplex(xx/53,zz/87));
    crest=smax(crest,hero,174);
    float gentle=fbm(x*.0036f+9,z*.0023f,5);
    float forest=.36f+.22f*gentle+.062f*simplex(x*.008f,z*.007f);
    float rise=smooth(290,1480,valley)*.23f;
    float basin=1-.74f*band(330,935,1720,2880,z);
    float wall=(.62f*forest+.14f+rise)*valley*basin + (sum-.70f)*137*smooth(70,640,valley);
    wall=max(wall,.16f*valley);
    wall=smax(wall,hero*smooth(245,673,valley),72);
    float ground=smin(crest,wall,195);
    // Talus below the tree line. Ramp down into a floodplain at the water's edge.
    float flood=max(0.f,shore);
    float bank=.125f*flood + (.68f+smooth(13,58,flood)*1.42f)*fbm(x*.041f,z*.036f,4)+.3f*ripple;
    ground=lerp(bank,ground,smooth(7,155+20*fine,flood+max(0.f,z-1792)+max(0.f,-z-970)));
    ground+=lith*48*smooth(48,131,valley)*smooth(440,130,valley);
    // The narrow gorge and its buttresses, carved into the same continuous mesh.
    float scale1=side>0?1.0f:.83f;
    float gorge=band(378,557,656+side*19,733+side*14,z);
    float tor=(132+17*fbm(x*.018f+side*5,z*.013f,4))*gorge*scale1;
    tor+=(60+12*fine)*gauss((z-((side>0)?365:415))/64);
    tor+=(28+8*fine)*gauss((z-((side>0)?105:218))/48);
    float ledge= .53f*fbm(x*.125f,z*.097f,3)+3.9f*fbm(z*.021f,side*94,4);
    float c=dis-halfWidth(z)+ledge+6*gauss((z-(side>0?622:571))/32)*gorge;
    float ramp=smooth(8-gorge*6,29-gorge*12,c);
    float rim=tor*ramp*(1-.48f*smooth(36,124,c));
    ground=smax(ground,rim+min(ground,15.f),4*smooth(3,12,c)+.03f);
    ground*=1.f-.38f*smooth(38,5,shore)*smooth(402,329,z);
    ground+=.26f*ripple*smooth(2,6,flood);
    // A broken arête behind the first crag. The smaller saddles are
    // recessed into a common flank to keep its silhouette irregular.
    if(x>860 && x<2060 && z>-35 && z<1220){
        float a=lerp(x,xx,.62f),b=lerp(z,zz,.61f);
        float face=horn(a,b,1453,617,846,1.07f,1.29f);
        face=smax(face,peak(a,b,1508,500,802,1.43f,.85f),63);
        face=smax(face,peak(a,b,1412,670,824,1.28f,1.06f),24);
        face+=lith*319+19*fine+34*fbm(xx*.021f,zz*.013f,4);
        float blend=band(882,1140,1821,2044,x)*band(-15,286,803,1186,z);
        ground=lerp(ground,smax(ground,face,36.f),blend);
    }
    if(x>2100.f) {
        float fold=fbm(x*.000213f+6,z*.00019f,3);
        float bedrock=fbm(x*.0012f,z*.0017f,5);
        float alpine=smooth(2100,4550,x);
        ground+=alpine*(182*fold+58*bedrock+18*simplex(x*.0043f,z*.0047f));
    }
    if(z<1850 && z>-970) {
        ground=lerp(bed,ground,smooth(-.9f,6.6f,shore));
        ground=max(ground,min(.10f*shore,3.f));
    }
    return ground;
}

inline vector<float> grid(float radius,float minSpacing,float edge,float grad,float quality) {
    vector<float> coords;
    for(float x=0;x<radius;) {
        coords.push_back(x);
        float step=std::max(minSpacing,(x-edge)*grad);
        x+=step*quality;
    }
    vector<float> out;
    for(int i=int(coords.size())-1;i>0;i--)out.push_back(-coords[i]);
    out.insert(out.end(),coords.begin(),coords.end());return out;
}
struct Land {
    vector<float> gx,gz;
    vector<float> height;
    int nx,nz;
    float H(int x,int z)const{ return height[z*nx+x]; }
    // Match the mesh diagonal exactly, so even small stones touch the ground.
    float at(float X,float Z,V* normal=nullptr) const {
        int j=int(std::upper_bound(gz.begin(),gz.end(),Z)-gz.begin())-1;
        j=max(0,min(nz-2,j));
        float dz=gz[j+1]-gz[j],tz=(Z-gz[j])/dz;
        float cx=lerp(glenX(gz[j]),glenX(gz[j+1]),tz);
        float x=X-cx;
        int i=int(std::upper_bound(gx.begin(),gx.end(),x)-gx.begin())-1;
        i=max(0,min(nx-2,i));
        float dx=gx[i+1]-gx[i],tx=(x-gx[i])/dx;
        float a=H(i,j),b=H(i+1,j),c=H(i,j+1),d=H(i+1,j+1);
        bool second=tx+tz>1;
        float hx=(second?d-c:b-a)/dx,hz=((second?d-b:c-a)-hx*(glenX(gz[j+1])-glenX(gz[j])))/dz;
        if(normal) *normal=norm(v(-hx,1,-hz));
        return second?d+(c-d)*(1-tx)+(b-d)*(1-tz):a+(b-a)*tx+(c-a)*tz;
    }
    void make(World &w,float detail) {
        double start=now();
        gx=grid(24500,.68f,26,.0050f,detail);
        gz=grid(26000,.83f,600,.0067f,detail);
        for(auto&z:gz)z+=140;
        nx=(int)gx.size();nz=(int)gz.size();
        height.resize(nx*nz);
        fprintf(stderr,"relief %d x %d\n",nx,nz);
        parallel(nz,[&](int j){
            float z=gz[j],cx=glenX(z);
            for(int i=0;i<nx;i++){
                float x=gx[i]+cx;
                height[j*nx+i]=relief(x,z,gx[i>0?i:1]-gx[i>0?i-1:0]);
            }
        });
        // Thermal creep redistributes unstable ridgelines to their angle of repose.
        vector<float> buf(height);
        for(int iter=0;iter<21;iter++){
            parallel(nz-2,[&](int row){
                int j=row+1;
                for(int i=1;i<nx-1;i++) {
                    float h=H(i,j);
                    float tanRepose=lerp(.58f,1.00f,smooth(236,825,h))+.15f*simplex(gx[i]*.008f,gz[j]*.008f);
                    float amount=smooth(11,40,h);
                    amount*=1-.98f*band(348,470,699,770,gz[j])*smooth(94,37,fabsf(gx[i]));
                    float diff=0;
                    auto flow=[&](float other,float dist){
                        float dh=other-h;
                        diff+=copysignf(max(0.f,fabsf(dh)-tanRepose*dist),dh);
                    };
                    flow(H(i-1,j),gx[i]-gx[i-1]);flow(H(i+1,j),gx[i+1]-gx[i]);
                    flow(H(i,j-1),gz[j]-gz[j-1]);flow(H(i,j+1),gz[j+1]-gz[j]);
                    buf[j*nx+i]=h+.211f*amount*diff;
                }
            });
            height.swap(buf);
        }
        // Frost shattering leaves a chipped surface on the eroded mountains.
        parallel(nz,[&](int j){
            for(int i=0;i<nx;i++){
                float& h=height[j*nx+i];if(h<165)continue;
                float x=gx[i]+glenX(gz[j]),z=gz[j];
                float r=gx[max(1,i)]-gx[max(1,i)-1];
                float crags=fbm(x*.023f+15,z*.022f,4)-.67f*fabsf(simplex(x*.064f,z*.05f));
                float grit=fbm(x*.118f,z*.148f,3);
                float add=(6.9f*crags+2.25f*grit)*smooth(165,630,h);
                h+=add*clamp(1.36f-r*.034f,.4f,1);
            }
        });
        Mesh earth;
        earth.pt.resize(nx*nz);
        earth.tri.resize((nx-1)*(nz-1)*2);
        parallel(nz,[&](int j){
            float z=gz[j],cx=glenX(z);
            for(int i=0;i<nx;i++){
                float x=gx[i]+cx,h=H(i,j);
                int l=max(0,i-1),r=min(nx-1,i+1),b=max(0,j-1),f=min(nz-1,j+1);
                V tang=v(gx[r]-gx[l],H(r,j)-H(l,j),0);
                V bitan=v(glenX(gz[f])-glenX(gz[b]),H(i,f)-H(i,b),gz[f]-gz[b]);
                V n=norm(cross(bitan,tang));
                float dr=0,ao=0;
                for(int d=1;d<=32;d*=2){
                    int il=max(i-d,0),ir=min(nx-1,i+d),jb=max(0,j-d),jf=min(nz-1,j+d);
                    float dx=(gx[ir]-gx[il]),dz=(gz[jf]-gz[jb]);
                    float curve=(H(il,j)+H(ir,j)-2*h)/dx+(H(i,jb)+H(i,jf)-2*h)/dz;
                    ao+=max(-.23f,min(curve,1.f));
                    if(d>=4)dr+=curve*.28f;
                }
                uint32_t tint=rgb(.5f+dr,.92f-ao*.13f,smooth(.2f,52.f,fabsf(gx[i])-halfWidth(z)),1);
                uint32_t u=j*nx+i,nx1=nx;
                earth.pt[u]={v(x,h,z),tint,n,0};
                if(i<nx-1 && j<nz-1){
                    int k=2*(j*(nx-1)+i);
                    earth.tri[k]={u,u+nx1,u+1};earth.tri[k+1]={u+nx1,u+nx1+1,u+1};
                }
            }
        });
        w.place(w.addMesh(std::move(earth)));
        fprintf(stderr,"terrain %.2fs\n",now()-start);
    }
};
}
