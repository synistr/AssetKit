#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
#include <math.h>

typedef struct {float pos[3][4],attr[3][4];} Triangle;
static uint32_t seed=831733;
static float unit(void) {
    seed=1664525u*seed+1013904223u;
    return (seed>>8)*(1.f/16777216);
}
static Triangle makeTest(unsigned num) {
    Triangle t={0};
    float px[3]={0,256,0},py[3]={0,0,256};
    float slopes[]={1.f/3,1.f/1070,1.f/128,0.008110293f};
    float h=0;
    if (num==1) {
        slopes[0]=nextafterf(slopes[0],0);
        slopes[1]=nextafterf(slopes[1],0);
        slopes[2]=nextafterf(slopes[2],0);
        slopes[3]=nextafterf(slopes[3],0);
    }
    if(num==2){px[1]=384;py[2]=384;}
    if(num==3){px[1]=320;py[2]=320;}
    if(num>=4&&num<16) {
        h=0.5f*(num-4);
        px[1]=256+h;py[2]=288+h;
    }
    if(num>=16){
      for(int i=0;i<3;i++){
        px[i]+=40*(unit()-.75f);
        py[i]+=40*(unit()-.75f);
      }
    }
    for(int i=0;i<3;i++){
        t.pos[i][0]=px[i]/64-1;
        t.pos[i][1]=1-py[i]/64;
        t.pos[i][3]=1;
        for(int k=0;k<4;k++){
            if(num<4)t.attr[i][k]=px[i]*slopes[k];
            else if(num<8)t.attr[i][k]=px[i]*slopes[k]+py[i]*slopes[(k+1)%4];
            else if(num<12)t.attr[i][k]=(px[i]-64)*slopes[k]+(py[i]-64)*slopes[(k+1)%4];
            else if(num<16)t.attr[i][k]=(px[i]-80.5f)*slopes[k];
            else t.attr[i][k]=2*unit()-1;
        }
    }
    return t;
}
int main(int argc,char **argv){
 @autoreleasepool {
  NSError *err=nil;
  id<MTLDevice> device=MTLCreateSystemDefaultDevice();
  if(!device)return 1;
  NSString *src=[NSString stringWithContentsOfFile:@(argv[2]) encoding:NSUTF8StringEncoding error:&err];
  if(!src){puts(err.description.UTF8String);return 2;}
  id<MTLCommandQueue> queue=[device newCommandQueue];
  MTLTextureDescriptor *desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA16Float width:128 height:128 mipmapped:NO];
  desc.usage=MTLTextureUsageRenderTarget;desc.storageMode=MTLStorageModePrivate;
  id<MTLTexture> output=[device newTextureWithDescriptor:desc];
  id<MTLBuffer> data=[device newBufferWithLength:128*128*16*sizeof(float) options:MTLResourceStorageModeShared];
  id<MTLLibrary> lib=[device newLibraryWithSource:src options:nil error:&err];
  if(!lib){puts(err.description.UTF8String);return 3;}
  MTLRenderPipelineDescriptor *pipeline=[MTLRenderPipelineDescriptor new];
  pipeline.vertexFunction=[lib newFunctionWithName:@"basicVertex"];
  pipeline.fragmentFunction=[lib newFunctionWithName:@"basicFragment"];
  pipeline.colorAttachments[0].pixelFormat=MTLPixelFormatRGBA16Float;
  id<MTLRenderPipelineState> state=[device newRenderPipelineStateWithDescriptor:pipeline error:&err];
  if(!state){puts(err.description.UTF8String);return 4;}
  FILE *f=fopen(argv[1],"wb");
  for(int i=0;i<40;i++)@autoreleasepool{
    Triangle t=makeTest(i);
    MTLRenderPassDescriptor *pass=[MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture=output;
    pass.colorAttachments[0].loadAction=MTLLoadActionDontCare;
    pass.colorAttachments[0].storeAction=MTLStoreActionDontCare;
    memset(data.contents,0,data.length);
    id<MTLCommandBuffer> cb=[queue commandBuffer];
    id<MTLRenderCommandEncoder> enc=[cb renderCommandEncoderWithDescriptor:pass];
    [enc setRenderPipelineState:state];
    [enc setFragmentBuffer:data offset:0 atIndex:0];
    [enc setVertexBytes:&t length:sizeof(t) atIndex:0];
    [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [enc endEncoding];[cb commit];[cb waitUntilCompleted];
    if(cb.error){puts(cb.error.description.UTF8String);return 5;}
    fwrite(&t,sizeof(t),1,f);
    fwrite(data.contents,1,data.length,f);
  }
  fclose(f);
 }
}
