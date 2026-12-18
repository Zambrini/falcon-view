#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include "rocks.hpp"
#include "avian.hpp"
#include <fstream>
#include <sstream>
#include <iostream>
#include <unistd.h>
#include <signal.h>
using namespace std;
static void fail(string msg){fprintf(stderr,"ERROR %s\n",msg.c_str());exit(1);}
static string contents(string path){ifstream in(path);if(!in)fail("cannot read "+path);return string(istreambuf_iterator<char>(in),{});}
struct Instance { V4 x,y,z;simd_uint4 offsets; };
struct View {V4 p,r,u,f;};
struct Params {
    View a,b;
    simd_uint4 dim;
    simd_uint4 mode;
    V4 light;
    V4 misc;
};
struct Options {
    int w=960,h=540,spp=2,fps=48,lo=0,hi=-1,mode=0,seed=1,flags=0;
    float mesh=1.68f,shutter=.44f,exposure=1,sunX=.06f,sunH=.453f;
    vector<float> times;
    string output="study/frame";
    bool pipe=false,live=false,survey=false;
    void parse(int argc,const char**argv) {
        for(int i=1;i<argc;i++){
            string key=argv[i];
            auto next=[&](){if(++i>=argc) fail("missing "+key);return string(argv[i]);};
            if(key=="-w"){w=stoi(next());h=w*9/16;}
            else if(key=="-s")spp=stoi(next());
            else if(key=="-fps")fps=stoi(next());
            else if(key=="-frames"){lo=stoi(next());hi=stoi(next());}
            else if(key=="-t"){
                string list=next();stringstream ss(list);string item;while(getline(ss,item,','))times.push_back(stof(item));
            } else if(key=="-o")output=next();
            else if(key=="-mesh")mesh=stof(next());
            else if(key=="-sun"){sunX=stof(next());sunH=stof(next());}
            else if(key=="-shutter")shutter=stof(next());
            else if(key=="-exposure")exposure=stof(next());
            else if(key=="-flags")flags=stoi(next());
            else if(key=="-mode")mode=stoi(next());
            else if(key=="-pipe")pipe=true;
            else if(key=="-live")live=true;
            else if(key=="-survey")survey=true;
            else fail("unexpected argument "+key);
        }
        if(w>1920||h>1080||w<16||w%16!=0||spp<1||fps<1||mesh<.71f)fail("choose width 16..1920 divisible by 16, 1+ samples and fps, mesh >= .71");
        if(times.empty()&&hi==-1)times.push_back(0);
    }
};
static id<MTLDevice> gpu;
static id<MTLCommandQueue> queueGPU;
using Buffer=id<MTLBuffer>;
using Texture=id<MTLTexture>;
using Kernel=id<MTLComputePipelineState>;
using Accel=id<MTLAccelerationStructure>;
static Buffer buffer(size_t length){auto b=[gpu newBufferWithLength:length options:MTLResourceStorageModeShared]; if(!b)fail("memory request "+to_string(length)); return b;}
static Texture texture(int w,int h,int d,MTLPixelFormat fmt) {
    MTLTextureDescriptor *desc=[MTLTextureDescriptor new];
    desc.textureType=d==1?MTLTextureType2D:MTLTextureType3D;
    desc.width=w;desc.height=h;desc.depth=d;
    desc.pixelFormat=fmt;desc.storageMode=MTLStorageModePrivate;
    desc.usage=MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite;
    auto t=[gpu newTextureWithDescriptor:desc];if(!t)fail("create texture");return t;
}
static void done(id<MTLCommandBuffer> cmd) {
    [cmd commit]; [cmd waitUntilCompleted];
    if(cmd.error){NSLog(@"%@",cmd.error);fail("gpu submission");}
}
struct Scene {
    Buffer vertices,faces,objects,transforms;
    vector<Accel> shapes;
    Accel tlas;
    void build(World&w){
        double start=now();
        size_t nv=0,nf=0;
        vector<uint32_t> vo,fo;
        for(auto&m:w.meshes){
            vo.push_back(unsigned(nv));fo.push_back(unsigned(nf));
            nv+=m.pt.size();nf+=m.tri.size();nf=(nf+3)&~3ul;
        }
        fprintf(stderr,"%zu meshes / %zu instances / %.2fM verts, %.2fM faces\n",w.meshes.size(),w.obj.size(),nv*1e-6,nf*1e-6);
        vertices=buffer(sizeof(Vertex)*nv);faces=buffer(sizeof(Face)*nf);
        NSMutableArray* arr=[NSMutableArray array];
        Buffer scratch=nil;
        for(size_t i=0;i<w.meshes.size();i++) {
            Mesh&m=w.meshes[i];
            if(m.tri.empty())fail("empty geometry");
            memcpy((Vertex*)vertices.contents+vo[i],m.pt.data(),m.pt.size()*sizeof(Vertex));
            memcpy((Face*)faces.contents+fo[i],m.tri.data(),m.tri.size()*sizeof(Face));
            auto tri=[MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
            tri.vertexBuffer=vertices;tri.vertexBufferOffset=size_t(vo[i])*sizeof(Vertex);tri.vertexStride=sizeof(Vertex);
            tri.indexBuffer=faces;tri.indexBufferOffset=size_t(fo[i])*sizeof(Face);tri.indexType=MTLIndexTypeUInt32;
            tri.triangleCount=m.tri.size();tri.opaque=YES;
            m=Mesh();
            auto desc=[MTLPrimitiveAccelerationStructureDescriptor descriptor];desc.geometryDescriptors=@[tri];
            MTLAccelerationStructureSizes sz=[gpu accelerationStructureSizesWithDescriptor:desc];
            if(!scratch||scratch.length<sz.buildScratchBufferSize)scratch=buffer(sz.buildScratchBufferSize);
            auto as=[gpu newAccelerationStructureWithSize:sz.accelerationStructureSize];
            if(!as)fail("BLAS");
            auto cmd=[queueGPU commandBuffer];auto enc=[cmd accelerationStructureCommandEncoder];
            [enc buildAccelerationStructure:as descriptor:desc scratchBuffer:scratch scratchBufferOffset:0];[enc endEncoding];done(cmd);
            shapes.push_back(as);[arr addObject:as];
            if(i==0)scratch=nil;
        }
        size_t no=w.obj.size();
        objects=buffer(no*sizeof(Instance));transforms=buffer(no*sizeof(MTLAccelerationStructureInstanceDescriptor));
        for(size_t i=0;i<no;i++) {
            const auto& o=w.obj[i];
            MTLAccelerationStructureInstanceDescriptor &d=((MTLAccelerationStructureInstanceDescriptor*)transforms.contents)[i];
            d.options=MTLAccelerationStructureInstanceOptionOpaque;
            d.mask=o.mask;d.intersectionFunctionTableOffset=0;d.accelerationStructureIndex=o.mesh;
            V axes[]={o.x,o.y,o.z,o.t};
            for(int k=0;k<4;k++) for(int j=0;j<3;j++)d.transformationMatrix.columns[k].elements[j]=axes[k][j];
            auto inv=[&](V a){return row(a/dot(a,a),0);};
            ((Instance*)objects.contents)[i]={inv(o.x),inv(o.y),inv(o.z),{vo[o.mesh],fo[o.mesh],o.tint,o.mesh}};
        }
        auto td=[MTLInstanceAccelerationStructureDescriptor descriptor];
        td.instancedAccelerationStructures=arr;
        td.instanceCount=no;td.instanceDescriptorBuffer=transforms;
        auto sz=[gpu accelerationStructureSizesWithDescriptor:td];
        tlas=[gpu newAccelerationStructureWithSize:sz.accelerationStructureSize];
        if(!scratch||scratch.length<sz.buildScratchBufferSize)scratch=buffer(sz.buildScratchBufferSize);
        auto cmd=[queueGPU commandBuffer];auto enc=[cmd accelerationStructureCommandEncoder];
        [enc buildAccelerationStructure:tlas descriptor:td scratchBuffer:scratch scratchBufferOffset:0];[enc endEncoding];done(cmd);
        fprintf(stderr,"RT build %.2fs, %.1f MB allocated\n",now()-start,gpu.currentAllocatedSize*.000001);
    }
};
struct Dynamic {
    Buffer points,faces,scratch;
    Accel shape;
    bool active=false,empty=false;
    void build(Mesh m){
        active=!m.tri.empty();
        if(!active && empty)return;
        empty=!active;
        if(empty)m.flat(v(0,-9000,0),v(0,-9000,1),v(1,-9000,0),v(0,1,0),0,0);
        size_t nv=m.pt.size()*sizeof(Vertex),nf=m.tri.size()*sizeof(Face);
        if(!points||points.length<nv)points=buffer(nv);
        if(!faces||faces.length<nf)faces=buffer(nf);
        memcpy(points.contents,m.pt.data(),nv);memcpy(faces.contents,m.tri.data(),nf);
        auto tri=[MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
        tri.vertexBuffer=points;tri.vertexStride=sizeof(Vertex);
        tri.indexBuffer=faces;tri.indexType=MTLIndexTypeUInt32;
        tri.triangleCount=m.tri.size();tri.opaque=YES;
        auto desc=[MTLPrimitiveAccelerationStructureDescriptor descriptor];
        desc.geometryDescriptors=@[tri];desc.usage=MTLAccelerationStructureUsagePreferFastBuild;
        auto sz=[gpu accelerationStructureSizesWithDescriptor:desc];
        if(!shape||shape.size<sz.accelerationStructureSize)shape=[gpu newAccelerationStructureWithSize:sz.accelerationStructureSize];
        if(!scratch||scratch.length<sz.buildScratchBufferSize)scratch=buffer(sz.buildScratchBufferSize);
        auto cmd=[queueGPU commandBuffer];auto enc=[cmd accelerationStructureCommandEncoder];
        [enc buildAccelerationStructure:shape descriptor:desc scratchBuffer:scratch scratchBufferOffset:0];[enc endEncoding];done(cmd);
    }
    void bind(id<MTLComputeCommandEncoder> enc,int index){
        [enc setAccelerationStructure:shape atBufferIndex:index];
        [enc setBuffer:points offset:0 atIndex:index+1];
        [enc setBuffer:faces offset:0 atIndex:index+2];
    }
};
struct Renderer {
    Scene scene;
    Dynamic flock,wings;
    Texture noise,volume,accum,wake;
    Buffer pixels;
    Kernel path,resolve,probe,glow,profile;
    Texture halo[7];
    Options o;
    void shaders(){
        string src;
        for(auto name:{"common","weather","mist","matter","water","life","main","finish"})src+="\n"+contents(string("source/")+name+".metal")+"\n";
        NSError *err=nil;
        auto opts=[MTLCompileOptions new];
        auto lib=[gpu newLibraryWithSource:[NSString stringWithUTF8String:src.c_str()] options:opts error:&err];
        if(err)fprintf(stderr,"%s\n",[[err localizedDescription] UTF8String]);
        if(!lib)fail("compiling shaders");
        auto kernel=[&](NSString* name){
            NSError *error=nil;
            auto k=[gpu newComputePipelineStateWithFunction:[lib newFunctionWithName:name] error:&error];
            if(!k){NSLog(@"%@",error);fail("pipeline");}
            return k;
        };
        path=kernel(@"pathTrace");resolve=kernel(@"resolve");probe=kernel(@"survey");profile=kernel(@"wallSample");glow=kernel(@"diffuseLight");
        if(!noise) {
            auto fields=kernel(@"makeNoise"),clouds=kernel(@"makeVolume");
            noise=texture(2048,2048,1,MTLPixelFormatRGBA8Unorm);
            volume=texture(128,128,128,MTLPixelFormatRGBA8Unorm);
            auto cmd=[queueGPU commandBuffer];
            for(int i=0;i<2;i++){
                Texture t=i==0?noise:volume;
                auto enc=[cmd computeCommandEncoder];
                [enc setComputePipelineState:i==0?fields:clouds];
                [enc setTexture:t atIndex:0];
                [enc dispatchThreads:MTLSizeMake(t.width,t.height,t.depth) threadsPerThreadgroup:MTLSizeMake(8,8,1)];
                [enc endEncoding];
            }
            done(cmd);
        }
    }
    void setup(Options opt){
        o=opt;
        gpu=MTLCreateSystemDefaultDevice();queueGPU=[gpu newCommandQueue];
        fprintf(stderr,"%s; %dx%d x %d, %.1fGB budget\n",gpu.name.UTF8String,o.w,o.h,o.spp,gpu.recommendedMaxWorkingSetSize*.000000001);
        if(!gpu.supportsRaytracing)fail("Metal ray tracing required");
        shaders();
        accum=texture(o.w,o.h,1,MTLPixelFormatRGBA32Float);pixels=buffer(o.w*o.h*4);
        for(int i=0;i<7;i++)halo[i]=texture(max(1,o.w>>(i+1)),max(1,o.h>>(i+1)),1,MTLPixelFormatRGBA16Float);
        World world;
        alpine::Land land;
        land.make(world,o.mesh);
        if(!(o.flags&2))alpine::woods(world,land,o.mesh);
        alpine::WakeField wf;
        if(!(o.flags&4))alpine::scree(world,land,wf,o.mesh);
        auto desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:wf.width height:wf.depth mipmapped:NO];
        desc.storageMode=MTLStorageModeShared;
        wake=[gpu newTextureWithDescriptor:desc];
        [wake replaceRegion:MTLRegionMake2D(0,0,wf.width,wf.depth) mipmapLevel:0 withBytes:wf.value.data() bytesPerRow:wf.width*4];
        scene.build(world);
    }
    void render(float t,int frame){
        double start=now();double gtime=0;
        Params p{};
        auto eye=[&](float q) {
            Sight s=gaze(q);
            return View{row(s.p,q),row(s.r,s.lens),row(s.u,s.bank),row(s.f,s.fold)};
        };
        float shutter=o.shutter*(1-.45f*band(18.19f,20.45f,28.8f,30.34f,t));
        p.a=eye(t-.5f*shutter/o.fps);p.b=eye(t+.5f*shutter/o.fps);
        p.light=row(norm(v(o.sunX,o.sunH,1)),t);
        // Resolve the articulated motion as well as the flight of the eye.
        // Refit the silhouettes several times during the virtual exposure.
        bool beating=(t>3.67f&&t<4.98f)||(t>10.f&&t<10.47f)||(t>18.99f&&t<20.22f)||(t>29.44f&&t<33.22f);
        int wingStep=beating?4:max(4,4*((o.spp+15)/16));
        int flockStep=(t>21.2f&&t<21.64f)?4:((t>6.7f&&t<9.4f)||(t>19&&t<21.7f))?16:o.spp;
        auto poseTime=[&](int part,int width) {
            float center=part+.5f*min(width,o.spp-part);
            return t+(center/o.spp-.5f)*shutter/o.fps;
        };
        for(int part=0;part<o.spp;part+=4)@autoreleasepool {
            if(part%flockStep==0) {
                p.light.w=poseTime(part,flockStep);
                flock.build((o.flags&8)?Mesh():avian::flock(p.light.w));
            }
            if(part%wingStep==0) {
                wings.build((o.flags&16)?Mesh():avian::wings(poseTime(part,wingStep)));
            }
            p.misc=V4{o.exposure,t,flock.active?1.f:0.f,wings.active?1.f:0.f};
            auto cmd=[queueGPU commandBuffer];
            for(int s=part;s<min(o.spp,part+4);s++){
                auto enc=[cmd computeCommandEncoder];
                p.dim=simd_uint4{unsigned(o.w),unsigned(o.h),unsigned(o.spp),unsigned(s)};
                p.mode=simd_uint4{unsigned(frame),unsigned(o.mode),unsigned(o.flags),0};
                [enc setComputePipelineState:path];
                [enc setAccelerationStructure:scene.tlas atBufferIndex:0];
                [enc setBuffer:scene.vertices offset:0 atIndex:1];
                [enc setBuffer:scene.faces offset:0 atIndex:2];
                [enc setBuffer:scene.objects offset:0 atIndex:3];
                [enc setBytes:&p length:sizeof(p) atIndex:4];
                flock.bind(enc,5);wings.bind(enc,8);
                [enc setTexture:accum atIndex:0];[enc setTexture:noise atIndex:1];[enc setTexture:volume atIndex:2];[enc setTexture:wake atIndex:3];
                for(auto as:scene.shapes)[enc useResource:as usage:MTLResourceUsageRead];
                [enc dispatchThreads:MTLSizeMake(o.w,o.h,1) threadsPerThreadgroup:MTLSizeMake(8,8,1)];
                [enc endEncoding];
            }
            if(part+4>=o.spp){
                for(int i=0;i<7;i++){
                    auto post=[cmd computeCommandEncoder];
                    [post setComputePipelineState:glow];
                    [post setTexture:(i==0?accum:halo[i-1]) atIndex:0];
                    [post setTexture:halo[i] atIndex:1];
                    float scale=i==0?1.f/o.spp:1.f;
                    [post setBytes:&scale length:sizeof(float) atIndex:0];
                    [post dispatchThreads:MTLSizeMake(halo[i].width,halo[i].height,1) threadsPerThreadgroup:MTLSizeMake(16,8,1)];
                    [post endEncoding];
                }
                auto enc=[cmd computeCommandEncoder];
                [enc setComputePipelineState:resolve];
                for(int i=0;i<7;i++)[enc setTexture:halo[i] atIndex:1+i];
                [enc setTexture:accum atIndex:0];[enc setBuffer:pixels offset:0 atIndex:0];
                [enc setBytes:&p length:sizeof(p) atIndex:1];
                [enc dispatchThreads:MTLSizeMake(o.w,o.h,1) threadsPerThreadgroup:MTLSizeMake(16,8,1)];
                [enc endEncoding];
            }
            done(cmd);gtime+=cmd.GPUEndTime-cmd.GPUStartTime;
        }
        auto data=(uint8_t*)pixels.contents;
        if(o.pipe) {
            if(fwrite(data,4,o.w*o.h,stdout)!=size_t(o.w*o.h))fail("frame sink");
        } else {
            char pathName[2048];
            snprintf(pathName,sizeof(pathName),"%s-%06d.ppm",o.output.c_str(),int(roundf(t*1000)));
            FILE*f=fopen(pathName,"wb");if(!f)fail(pathName);
            fprintf(f,"P6\n%d %d\n255\n",o.w,o.h);
            vector<unsigned char> out(o.w*o.h*3);
            for(int i=0;i<o.w*o.h;i++)memcpy(out.data()+i*3,data+4*i,3);
            fwrite(out.data(),3,size_t(o.w*o.h),f);fclose(f);
        }
        fprintf(stderr,"frame %04d t=%7.3f %.3f s [GPU %.3f]\n",frame,t,now()-start,gtime);
    }
    void distances(){
        Buffer dists=buffer(400*170*sizeof(V2));
        auto cb=[queueGPU commandBuffer];
        auto profileEnc=[cb computeCommandEncoder];
        [profileEnc setComputePipelineState:profile];[profileEnc setAccelerationStructure:scene.tlas atBufferIndex:0];
        [profileEnc setBuffer:dists offset:0 atIndex:1];
        for(auto as:scene.shapes)[profileEnc useResource:as usage:MTLResourceUsageRead];
        [profileEnc dispatchThreads:MTLSizeMake(400,170,1) threadsPerThreadgroup:MTLSizeMake(16,8,1)];
        [profileEnc endEncoding];done(cb);
        FILE* canyon=fopen("study/canyon.csv","w");
        if(canyon){
            fprintf(canyon,"channel,z,height,left,right\n");
            for(int x=0;x<400;x++)for(int j=0;j<170;j++){
                V2 v=((V2*)dists.contents)[x+j*400];float z=x+329;
                fprintf(canyon,"%.3f,%.2f,%.2f,%.3f,%.3f\n",channel(z),z,j+.5f,v.x,v.y);
            }
            fclose(canyon);
        }
        int n=int(durationSeconds*240)+1;
        Buffer loc=buffer(n*sizeof(V4)),hits=buffer(n*sizeof(V4));
        for(int i=0;i<n;i++)((V4*)loc.contents)[i]=row(position(i/240.f),i/240.f);
        auto cmd=[queueGPU commandBuffer];
        auto enc=[cmd computeCommandEncoder];
        [enc setComputePipelineState:probe];
        [enc setAccelerationStructure:scene.tlas atBufferIndex:0];
        [enc setBuffer:loc offset:0 atIndex:1];[enc setBuffer:hits offset:0 atIndex:2];
        [enc setTexture:noise atIndex:0];[enc setTexture:wake atIndex:1];
        for(auto as:scene.shapes)[enc useResource:as usage:MTLResourceUsageRead];
        [enc dispatchThreadgroups:MTLSizeMake(n,1,1) threadsPerThreadgroup:MTLSizeMake(256,1,1)];
        [enc endEncoding];done(cmd);
        V minD=v(100,100,100),when=v(0,0,0);
        printf("time,x,y,z,nearest,water_envelope,water\n");
        for(int i=0;i<n;i++){
            V4 h=((V4*)hits.contents)[i],eye=((V4*)loc.contents)[i];
            printf("%.5f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f\n",eye.w,eye.x,eye.y,eye.z,h.x,h.y,h.z);
            for(int k=0;k<3;k++)if(h[k]<minD[k]){minD[k]=h[k];when[k]=h.w;}
        }
        for(int i=0;i<3;i++)fprintf(stderr,"%s min %.4fm at t=%.3fs\n",i==0?"rock or foliage":i==1?"wave envelope":"wave at centre",minD[i],when[i]);
    }
    void run(){
        if(o.survey){distances();return;}
        if(o.hi>=0){for(int i=o.lo;i<o.hi;i++) @autoreleasepool {render(float(i)/o.fps,i);}}
        else for(float t:o.times)@autoreleasepool {render(t,int(roundf(t*o.fps)));}
        if(o.live) {
            string line;
            while(getline(cin,line)) @autoreleasepool {
                if(line=="q")break;
                if(line=="r"){shaders();continue;}
                istringstream ss(line);
                float t;while(ss>>t)render(t,int(roundf(t*o.fps)));
            }
        }
    }
};
int main(int argc,const char**argv){
    @autoreleasepool {
        Options o;o.parse(argc,argv);
        Renderer r;r.setup(o);r.run();
    }
}
