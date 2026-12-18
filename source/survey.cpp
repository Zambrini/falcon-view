#include "land.hpp"
int main(){
    for(int z=-600;z<=2000;z+=200){
        printf("z=%d\n",z);
        for(int x=-300;x<=1600;x+=50)printf("%4d ",x);
        printf("\n");
        for(int x=-300;x<=1600;x+=50)printf("%4d ",(int)alpine::relief(x,z,1));
        printf("\n");
    }
    for(int x=0;x<=1800;x+=90){
        float sum=0,mean=0,peak=0,rms=0,maxSlope=0;
        for(float z=-800;z<1000;z+=4) {
            float h=alpine::relief(x,z,2);
            float slope=hypotf(alpine::relief(x+2,z,2)-h,alpine::relief(x,z+2,2)-h)/2;
            mean+=h;peak=max(peak,h);rms+=slope;maxSlope=max(maxSlope,slope);sum+=1;
        }
        printf("x %4d mean %5.0f max %5.0f slope %5.2f max %5.1f\n",x,mean/sum,peak,rms/sum,maxSlope);
    }
}
