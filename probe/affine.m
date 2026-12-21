#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
#include <math.h>

typedef struct {float pos[3][4],attr[3][4];} Triangle;
static uint32_t seed=831733;
static float viewport, offsetX, offsetY;
static float unit(void){
    seed=1664525u*seed+1013904223u;
    return (seed>>8)*(1.f/16777216);
}
static float subpx(float x){return roundf(x*256.f)/256.f;}
static Triangle makeTest(unsigned j,unsigned k){
    Triangle t={0};
    float w=1024,h=1024;
    if(j==1||j==4||j==7||j==9)w=256+(k%1024);
    if(j==2||j==5||j==8||j==10)w=subpx(192+1200*unit());
    if(j==6||j==7||j==8||j==9||j==10)h=subpx(96+940*unit());
    if(j==11||j==12){
        w=(float[]){1070.f,1028.6640625f,1024.f,602.f,422.f,302.f,612.f,604.f}[k%8];
        h=(float[]){125.59765625f,90.31640625f,108.0390625f,89.8671875f,63.5078125f,45.93359375f,93.f,60.f}[k%8];
    }
    if(j>=13) {w=subpx(150+1500*unit());h=subpx(150+1500*unit());}
    float x=subpx(w*(.05f+.72f*unit())),y=subpx(h*(.015f+.115f*unit()));
    if(j==12||j==13)y=subpx(h*(.15f+.1f*unit()));
    if(j==6||j==7||j==8)x=w*.25f;
    if(j==1||j==2||j==6||j==7||j==8) x=subpx(w*(.125f+.125f*((k>>10)%5)));
    float px[3]={-x,w-x,-x},py[3]={-y,-y,h-y};
    if(j==11||j==12||j==13){
        px[2]=h-x;
        if(j==12){px[2]=w-h-x;if(x<w*.35f)px[2]=h-x;}
    }
    if(j>=14){
        px[2]=subpx(w*(unit()-.5f)*.24f)-x;
        py[1]=subpx(h*unit()*.15f)-y;
    }
    for(int i=0;i<3;i++){
        t.pos[i][0]=(px[i]+offsetX)*2.f/viewport-1;
        t.pos[i][1]=1-(py[i]+offsetY)*2.f/viewport;
        t.pos[i][3]=1;
    }
    float d=(px[1]-px[0])*(py[2]-py[0])-(py[1]-py[0])*(px[2]-px[0]);
    float a=(x*(py[2]-py[0])-y*(px[2]-px[0]))/d;
    float b=(y*(px[1]-px[0])-x*(py[1]-py[0]))/d;
    for(int k=0;k<4;k++){
        float l=0,r=0,v=0;
        if(j<=2||j==6||j==7||j==8)l=k==0?1:k==1?.5f:k==2?1.f/3:unit();
        else l=2*unit()-1;
        if(j>=9)r=2*unit()-1;
        if(j==11||j==12||j==13) r=k%2==0?l*(px[2]+x)/w:r;
        v=-(a*l+b*r);
        if(k==3&&j>=13)v=2*unit()-1;
        if(j==15)v=0;
        if(j==0&&k==0)v=-.5f;
        t.attr[0][k]=v;t.attr[1][k]=v+l;t.attr[2][k]=v+r;
    }
    return t;
}
int main(int argc,char **argv){
 @autoreleasepool {
    viewport=argc>2?atoi(argv[2]):1024;
    offsetX=argc>3?atoi(argv[3]):0;
    offsetY=argc>4?atoi(argv[4]):offsetX;
    NSError *err=nil;
    id<MTLDevice> d=MTLCreateSystemDefaultDevice();
    if(!d)return 1;
    NSString *src=[NSString stringWithContentsOfFile:@"probe/affine.metal" encoding:NSUTF8StringEncoding error:&err];
    if(!src)return 2;
    id<MTLLibrary> lib=[d newLibraryWithSource:src options:nil error:&err];
    if(!lib){
        puts(err.description.UTF8String);
        src=[src stringByReplacingOccurrencesOfString:@"interpolation::no_perspective" withString:@"interpolation::perspective"];
        lib=[d newLibraryWithSource:src options:nil error:&err];
    }
    if(!lib){puts(err.description.UTF8String);return 3;}
    MTLTextureDescriptor *desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA16Float width:viewport height:viewport mipmapped:NO];
    desc.storageMode=MTLStorageModePrivate;desc.usage=MTLTextureUsageRenderTarget;
    id<MTLTexture> tex=[d newTextureWithDescriptor:desc];
    MTLRenderPipelineDescriptor *pipeline=[MTLRenderPipelineDescriptor new];
    pipeline.vertexFunction=[lib newFunctionWithName:@"makeVertex"];
    pipeline.fragmentFunction=[lib newFunctionWithName:@"measure"];
    pipeline.colorAttachments[0].pixelFormat=tex.pixelFormat;
    id<MTLRenderPipelineState> state=[d newRenderPipelineStateWithDescriptor:pipeline error:&err];
    if(!state){puts(err.description.UTF8String);return 4;}
    id<MTLCommandQueue> queue=[d newCommandQueue];
    FILE *f=fopen(argv[1],"wb");
    if(!f)return 5;
    const unsigned n=5120;
    id<MTLBuffer> verts=[d newBufferWithLength:sizeof(Triangle)*n options:MTLResourceStorageModeShared];
    id<MTLBuffer> data=[d newBufferWithLength:n*16*16 options:MTLResourceStorageModeShared];
    for(int j=0;j<16;j++)@autoreleasepool{
        memset(data.contents,0,data.length);
        for(unsigned k=0;k<n;k++)((Triangle *)verts.contents)[k]=makeTest(j,k);
        MTLRenderPassDescriptor *pass=[MTLRenderPassDescriptor renderPassDescriptor];
        pass.colorAttachments[0].texture=tex;
        pass.colorAttachments[0].loadAction=MTLLoadActionDontCare;
        pass.colorAttachments[0].storeAction=MTLStoreActionDontCare;
        id<MTLCommandBuffer> cb=[queue commandBuffer];
        id<MTLRenderCommandEncoder> enc=[cb renderCommandEncoderWithDescriptor:pass];
        [enc setRenderPipelineState:state];
        [enc setScissorRect:(MTLScissorRect){(NSUInteger)offsetX,(NSUInteger)offsetY,16,16}];
        [enc setVertexBuffer:verts offset:0 atIndex:0];
        [enc setFragmentBuffer:data offset:0 atIndex:0];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3 instanceCount:n];
        [enc endEncoding];[cb commit];[cb waitUntilCompleted];
        if(cb.error){puts(cb.error.description.UTF8String);return 6;}
        fwrite(verts.contents,1,verts.length,f);fwrite(data.contents,1,data.length,f);
        unsigned valid=0;
        for(int i=0;i<n;i++)valid+=((float*)data.contents)[i*64+31]!=0;
        printf("group %d: %u visible\n",j,valid);
    }
    fclose(f);
 }
}
