#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <math.h>
typedef struct {float scale,aspect,inset,end,radius,weight,slope,angleScale;} Draw;
static Draw attrs(int i) {
    float weight=i==2?22.f:(i==3?4.f/3:0.f);
    float bleed=weight>0?weight+1:0;
    float width=i==1?3072:1024+2*bleed;
    float u=1.f/width;
    if(i==2)u=nextafterf(u,0);
    float corner=293.76f;
    float inset=((corner-weight)*0.29289323f+bleed)+bleed;
    if(i==0)inset+=22;
    if(i==1||i==4)inset=0;
    Draw d={width/512,width*u,inset*(1.f/width), (512-corner)*u,corner*u,weight*u,(float)(_Float16)(width/22),1.f/(2*(float)M_PI)};
    if (i>=5) {
        float rad=i==5?300:(i==6?210:150);
        float side=rad*2+2;
        float u=1.f/side;
        d=(Draw){side/512,1,(rad*0.29289323f+2)*u,0,rad*u,0,0,d.angleScale};
    }
    d.angleScale=i>=6?(i==6?210:150):512;
    if(i==5)d.angleScale=300;
    if(i>=5)d.scale=(2*d.angleScale+2)/d.angleScale;
    if(i==8) { d=(Draw){602.f/512,1,(300*.29289323f+2)/602,0,300.f/602,0,0,512}; }
    return d;
}
int main(int argc,char **argv){
 @autoreleasepool {
  setbuf(stdout,NULL);
  NSError *err=nil;
  id<MTLDevice> device=MTLCreateSystemDefaultDevice();
  if(!device)return 1;
  printf("Device %s\n",device.name.UTF8String);
  NSString *path=@(argv[1]);
  NSString *src=[NSString stringWithContentsOfFile:@(argv[2]) encoding:NSUTF8StringEncoding error:&err];
  if(!src){puts(err.description.UTF8String);return 2;}
  id<MTLCommandQueue> queue=[device newCommandQueue];
  MTLTextureDescriptor *desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA16Float width:1024 height:1024 mipmapped:NO];
  desc.usage=MTLTextureUsageRenderTarget;desc.storageMode=MTLStorageModePrivate;
  id<MTLTexture> output=[device newTextureWithDescriptor:desc];
  id<MTLBuffer> data=[device newBufferWithLength:1024*1024*16*sizeof(float) options:MTLResourceStorageModeShared];
  uint16_t ids[]={4,0,5,1,6,2,7,3,4,0, 0,1,3,2};
  id<MTLBuffer> indices=[device newBufferWithBytes:ids length:sizeof(ids) options:MTLResourceStorageModeShared];
  for(int mode=0;mode<1;mode++) {
   MTLCompileOptions *opts=[MTLCompileOptions new];
   opts.mathMode=mode==0 ? MTLMathModeFast : MTLMathModeRelaxed;
   id<MTLLibrary> lib=[device newLibraryWithSource:src options:opts error:&err];
   if(!lib){puts(err.description.UTF8String);src=[src stringByReplacingOccurrencesOfString:@",float3 coords [[barycentric_coord,center_perspective]]" withString:@""];src=[src stringByReplacingOccurrencesOfString:@"float4(coords,float(id))" withString:@"float4(v.weight,float(id))"];lib=[device newLibraryWithSource:src options:opts error:&err];}
   if(!lib){puts(err.description.UTF8String);return 3;}
   MTLRenderPipelineDescriptor *pipeline=[MTLRenderPipelineDescriptor new];
   pipeline.vertexFunction=[lib newFunctionWithName:@"sampleVertices"];
   pipeline.fragmentFunction=[lib newFunctionWithName:@"sampleQuad"];
   pipeline.colorAttachments[0].pixelFormat=MTLPixelFormatRGBA16Float;
   id<MTLRenderPipelineState> state=[device newRenderPipelineStateWithDescriptor:pipeline error:&err];
   if(!state){puts(err.description.UTF8String);return 4;}
   for(int i=0;i<9;i++)@autoreleasepool{
    Draw d=attrs(i);
    id<MTLBuffer> corners=[device newBufferWithLength:320 options:MTLResourceStorageModeShared];
    printf("test %d %d scale %.9g aspect %.9g end %.9g inset %.9g\n",mode,i,d.scale,d.aspect,d.end,d.inset);
    MTLRenderPassDescriptor *pass=[MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture=output;
    pass.colorAttachments[0].loadAction=MTLLoadActionDontCare;
    pass.colorAttachments[0].storeAction=MTLStoreActionStore;
    memset(data.contents,0,data.length);
    id<MTLCommandBuffer> cb=[queue commandBuffer];
    id<MTLRenderCommandEncoder> enc=[cb renderCommandEncoderWithDescriptor:pass];
    [enc setRenderPipelineState:state];
    [enc setFragmentBuffer:data offset:0 atIndex:1];
    [enc setVertexBytes:&d length:sizeof(d) atIndex:0];
    [enc setFragmentBytes:&d length:sizeof(d) atIndex:0];
    [enc setVertexBuffer:corners offset:0 atIndex:1];
    [enc setVertexBuffer:corners offset:160 atIndex:2];
    [enc setViewport:(MTLViewport){0,0,2*d.angleScale,2*d.angleScale,0,1}];
    [enc drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:d.inset==0?4:10];
    [enc endEncoding];[cb commit];[cb waitUntilCompleted];
    if(cb.error){puts(cb.error.description.UTF8String);return 5;}
    float *p=data.contents;
    NSString *file=[path stringByAppendingPathComponent:[NSString stringWithFormat:@"interp%d_%d.f32",mode,i]];
    FILE *f=fopen(file.fileSystemRepresentation,"wb");
    fwrite(corners.contents,1,320,f);
    unsigned n=(unsigned)(2*d.angleScale);
    for(unsigned y=0;y<n;y++) {
      if(y%32>1&&y%32<30&&y>=8&&y<n-8&&abs((int)y-(int)n/2)>5)continue;
      fwrite(p+16*y*1024,64,n,f);
    }
    fclose(f);
   }
  }
 }
}
