#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
#include <math.h>

int main(int argc,char **argv){
 @autoreleasepool {
    const unsigned viewport=1024;
    NSError *err=nil;
    id<MTLDevice> d=MTLCreateSystemDefaultDevice();
    if(!d)return 1;
    NSString *src=[NSString stringWithContentsOfFile:@"probe/segment.metal" encoding:NSUTF8StringEncoding error:&err];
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
    pipeline.vertexFunction=[lib newFunctionWithName:@"segment"];
    pipeline.fragmentFunction=[lib newFunctionWithName:@"measureSegment"];
    pipeline.colorAttachments[0].pixelFormat=tex.pixelFormat;
    id<MTLRenderPipelineState> state=[d newRenderPipelineStateWithDescriptor:pipeline error:&err];
    if(!state){puts(err.description.UTF8String);return 4;}
    id<MTLCommandQueue> queue=[d newCommandQueue];
    FILE *f=fopen(argv[1],"wb");
    if(!f)return 5;

    printf("GPU %s\n", d.name.UTF8String);
    id<MTLBuffer> data=[d newBufferWithLength:632*632*16 options:MTLResourceStorageModeShared];
    for(uint32_t k=0;k<4;k++)@autoreleasepool {
        float width=630.f+2.f*(k%2);
        double h=21*sqrt(2.0);
        double side=600+sqrt(2.0);
        float map[]={(float)(2*side/width),(float)(-2*side/width),
                     (float)(-2*h/width),(float)(-2*h/width),
                     (float)((h-side)/width),(float)((h+side)/width),
                     10.10152530670166f,.476190447807312f,20.250669479370117f,.0476190485060215f};
        if(k>=2){
            float inv=2.f/width;
            map[0]=(float)side*inv;map[1]=-map[0];
            map[2]=map[3]=-(float)h*inv;
            map[4]=fmaf(((width-(float)side)+(float)h)*.5f,inv,-1.f);
            map[5]=fmaf(((width-(float)side)-(float)h)*.5f,-inv,1.f);
        }
        fwrite(map,1,sizeof(map),f);
        memset(data.contents,0xFF,data.length);
        MTLRenderPassDescriptor *pass=[MTLRenderPassDescriptor renderPassDescriptor];
        pass.colorAttachments[0].texture=tex;
        pass.colorAttachments[0].loadAction=MTLLoadActionDontCare;
        pass.colorAttachments[0].storeAction=MTLStoreActionDontCare;
        id<MTLCommandBuffer> cb=[queue commandBuffer];
        id<MTLRenderCommandEncoder> enc=[cb renderCommandEncoderWithDescriptor:pass];
        [enc setRenderPipelineState:state];
        [enc setViewport:(MTLViewport){0,0,width,width,0,1}];
        [enc setScissorRect:(MTLScissorRect){0,0,(NSUInteger)width,(NSUInteger)width}];
        [enc setVertexBytes:map length:sizeof(map) atIndex:0];
        [enc setFragmentBuffer:data offset:0 atIndex:1];
        [enc setFragmentBytes:map length:sizeof(map) atIndex:0];
        [enc drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:10];
        [enc endEncoding];[cb commit];[cb waitUntilCompleted];
        if(cb.error){puts(cb.error.description.UTF8String);return 6;}
        fwrite(data.contents,1,data.length,f);
    }
    fclose(f);
 }
}
