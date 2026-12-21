#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
#include <math.h>

int main(int argc,char **argv){
 @autoreleasepool {
    const unsigned viewport=1024;
    NSError *err=nil;
    id<MTLDevice> d=MTLCreateSystemDefaultDevice();
    if(!d)return 1;
    NSString *src=[NSString stringWithContentsOfFile:@"probe/inverse_area.metal" encoding:NSUTF8StringEncoding error:&err];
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
    pipeline.vertexFunction=[lib newFunctionWithName:@"area"];
    pipeline.fragmentFunction=[lib newFunctionWithName:@"measure"];
    pipeline.colorAttachments[0].pixelFormat=tex.pixelFormat;
    id<MTLRenderPipelineState> state=[d newRenderPipelineStateWithDescriptor:pipeline error:&err];
    if(!state){puts(err.description.UTF8String);return 4;}
    id<MTLCommandQueue> queue=[d newCommandQueue];
    FILE *f=fopen(argv[1],"wb");
    if(!f)return 5;
    const unsigned n=65536;
    id<MTLBuffer> data=[d newBufferWithLength:n*4 options:MTLResourceStorageModeShared];
    for(uint32_t start=0;start<16777216;start+=n)@autoreleasepool{
        memset(data.contents,0xFF,data.length);
        MTLRenderPassDescriptor *pass=[MTLRenderPassDescriptor renderPassDescriptor];
        pass.colorAttachments[0].texture=tex;
        pass.colorAttachments[0].loadAction=MTLLoadActionDontCare;
        pass.colorAttachments[0].storeAction=MTLStoreActionDontCare;
        id<MTLCommandBuffer> cb=[queue commandBuffer];
        id<MTLRenderCommandEncoder> enc=[cb renderCommandEncoderWithDescriptor:pass];
        [enc setRenderPipelineState:state];
        [enc setScissorRect:(MTLScissorRect){256,256,1,1}];
        [enc setVertexBytes:&start length:4 atIndex:0];
        [enc setFragmentBuffer:data offset:0 atIndex:0];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3 instanceCount:n];
        [enc endEncoding];[cb commit];[cb waitUntilCompleted];
        if(cb.error){puts(cb.error.description.UTF8String);return 6;}
        fwrite(data.contents,1,data.length,f);
        if((start&1048575)==0){
            float *p=data.contents;
            printf("interval %u first %.10g last %.10g\n",start,p[0],p[n-1]);
            if(!isfinite(p[0])||!isfinite(p[n-1]))return 7;
        }
    }
    fclose(f);
 }
}
