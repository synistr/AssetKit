#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
#include <math.h>

int main(int argc,char **argv){
 @autoreleasepool {
    const unsigned viewport=1024;
    NSError *err=nil;
    id<MTLDevice> d=MTLCreateSystemDefaultDevice();
    if(!d)return 1;
    NSString *src=[NSString stringWithContentsOfFile:@"probe/order.metal" encoding:NSUTF8StringEncoding error:&err];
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
    const unsigned n=4096;
    id<MTLBuffer> data=[d newBufferWithLength:n*128 options:MTLResourceStorageModeShared];
    id<MTLBuffer> table=[d newBufferWithLength:n*4 options:MTLResourceStorageModeShared];
    for(uint32_t i=0;i<n;i++) {
        float r=1+(i*0.5f);
        ((float*)table.contents)[i]=i<n/2?6*r/(2*r+2):1.501f+3.99f*(i-n/2)/(n/2);
    }
    printf("%s\n", d.name.UTF8String);
    fwrite(table.contents,1,table.length,f);
    for(uint32_t mode=0;mode<18;mode++)
    for(uint32_t j=0;j<5;j++)@autoreleasepool{
        const NSUInteger pos=(NSUInteger[]){0,192,416,512,992}[j];
        memset(data.contents,0xFF,data.length);
        MTLRenderPassDescriptor *pass=[MTLRenderPassDescriptor renderPassDescriptor];
        pass.colorAttachments[0].texture=tex;
        pass.colorAttachments[0].loadAction=MTLLoadActionDontCare;
        pass.colorAttachments[0].storeAction=MTLStoreActionDontCare;
        id<MTLCommandBuffer> cb=[queue commandBuffer];
        id<MTLRenderCommandEncoder> enc=[cb renderCommandEncoderWithDescriptor:pass];
        [enc setRenderPipelineState:state];
        [enc setScissorRect:(MTLScissorRect){pos,pos,2,2}];
        [enc setVertexBuffer:table offset:0 atIndex:0];
        [enc setFragmentBuffer:data offset:0 atIndex:0];
        [enc setVertexBytes:&mode length:4 atIndex:1];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6 instanceCount:n];
        [enc endEncoding];[cb commit];[cb waitUntilCompleted];
        if(cb.error){puts(cb.error.description.UTF8String);return 6;}
        fwrite(data.contents,1,data.length,f);
        printf("origin %lu, first %.10g\n",pos,((float *)data.contents)[0]);
    }
    fclose(f);
 }
}
