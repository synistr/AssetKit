#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
#include <math.h>

int main(int argc,char **argv){
 @autoreleasepool {
    const unsigned viewport=1024;
    NSError *err=nil;
    id<MTLDevice> d=MTLCreateSystemDefaultDevice();
    if(!d)return 1;
    NSString *src=[NSString stringWithContentsOfFile:@"probe/align.metal" encoding:NSUTF8StringEncoding error:&err];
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
    pipeline.vertexFunction=[lib newFunctionWithName:@"project"];
    pipeline.fragmentFunction=[lib newFunctionWithName:@"sampleSquare"];
    pipeline.colorAttachments[0].pixelFormat=tex.pixelFormat;
    id<MTLRenderPipelineState> state=[d newRenderPipelineStateWithDescriptor:pipeline error:&err];
    if(!state){puts(err.description.UTF8String);return 4;}
    id<MTLCommandQueue> queue=[d newCommandQueue];
    FILE *f=fopen(argv[1],"wb");
    if(!f)return 5;
    id<MTLBuffer> data=[d newBufferWithLength:1024*1024*16 options:MTLResourceStorageModeShared];
    const unsigned radii[]={150,224,255,296,297,298,299,300,301,302,303,304,305,307,312,380,
                            93,132,180,254,283,311,318,320,333,350,409};
    uint32_t *edge=malloc(1024*1024*4);
    for(unsigned n=0;n<sizeof(radii)/sizeof(*radii);n++) {
      int r=radii[n],width=2*r+2;
      unsigned count=0;
      for(int y=0;y<width;y++)for(int x=0;x<width;x++) {
          double dx=x-r-.5,dy=y-r-.5;
          if(fabs(sqrt(dx*dx+dy*dy)-r)<2.5)edge[count++]=y*1024+x;
      }
      int prev=0;
      for(unsigned align=1;align<=128;align*=2){
        int w=(width+align-1)&-align;
        if(w==prev)continue;
        prev=w;
        float maps[4][4];
        int used=0;
        for(int mode=0;mode<4;mode++)@autoreleasepool {
          float inv=2.f/w, length=6*r, x=1-2*r;
          float approx=1.f/length;
          float map[]={mode==0?2*length/w:length*inv,
                       mode==0?(float)(2*(double)x/w-1):
                       mode==1?fmaf(x,inv,-1.f):
                       mode==2?((volatile float){x*inv})-1:2*x/w-1,
                       length*approx,r*approx};
          int repeated=0;
          for(int l=0;l<used;l++)if(memcmp(map,maps[l],16)==0)repeated=1;
          memcpy(maps[used++],map,16);
          float row[]={r,w,mode,count,map[0],map[1],map[2],map[3]};
          fwrite(row,1,sizeof(row),f);
          if(repeated)continue;
          MTLRenderPassDescriptor *pass=[MTLRenderPassDescriptor renderPassDescriptor];
          pass.colorAttachments[0].texture=tex;
          pass.colorAttachments[0].loadAction=MTLLoadActionDontCare;
          pass.colorAttachments[0].storeAction=MTLStoreActionDontCare;
          id<MTLCommandBuffer> cb=[queue commandBuffer];
          id<MTLRenderCommandEncoder> enc=[cb renderCommandEncoderWithDescriptor:pass];
          [enc setRenderPipelineState:state];
          [enc setViewport:(MTLViewport){0,0,w,w,0,1}];
          [enc setScissorRect:(MTLScissorRect){0,0,(NSUInteger)width,(NSUInteger)width}];
          [enc setVertexBytes:map length:sizeof(map) atIndex:0];
          [enc setFragmentBuffer:data offset:0 atIndex:1];
          [enc setFragmentBytes:map length:sizeof(map) atIndex:0];
          [enc drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
          [enc endEncoding];[cb commit];[cb waitUntilCompleted];
          if(cb.error){puts(cb.error.description.UTF8String);return 6;}
          uint8_t *base=data.contents;
          for(unsigned i=0;i<count;i++)fwrite(base+edge[i]*16,1,16,f);
        }
      }
      printf("r=%d, %u edge samples\n",r,count);
    }
    free(edge);
    fclose(f);
 }
}
