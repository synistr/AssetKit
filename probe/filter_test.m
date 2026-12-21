#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
int main(int argc,char **argv){
 @autoreleasepool {
    NSError *err=nil;
    id<MTLDevice> d=MTLCreateSystemDefaultDevice();
    if(!d)return 1;
    NSString *src=[NSString stringWithContentsOfFile:@"probe/filter_test.metal" encoding:NSUTF8StringEncoding error:&err];
    if(!src)return 2;
    id<MTLLibrary> lib=[d newLibraryWithSource:src options:nil error:&err];
    if(!lib){puts(err.description.UTF8String);return 3;}
    id<MTLComputePipelineState> p=[d newComputePipelineStateWithFunction:[lib newFunctionWithName:@"filterTest"] error:&err];
    if(!p){puts(err.description.UTF8String);return 4;}
    MTLTextureDescriptor *desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRG16Float width:1026 height:1026 mipmapped:NO];
    desc.storageMode=MTLStorageModeShared;
    id<MTLTexture> tex=[d newTextureWithDescriptor:desc];
    NSData *image=[NSData dataWithContentsOfFile:@(argv[1])];
    if(!tex||image.length!=1026*1026*4)return 5;
    [tex replaceRegion:MTLRegionMake2D(0,0,1026,1026) mipmapLevel:0 withBytes:image.bytes bytesPerRow:4104];
    int count=4;
    float weights[]={.657535493f,.182184413f,2.44915581f,.175756738f,4.40918207f,.100408725f,6.37037420f,.0416501239f};
    unsigned n=1026*1026;
    id<MTLBuffer> data=[d newBufferWithLength:n*48 options:MTLResourceStorageModeShared];
    id<MTLCommandQueue> queue=[d newCommandQueue];
    id<MTLCommandBuffer> cb=[queue commandBuffer];
    id<MTLComputeCommandEncoder> enc=[cb computeCommandEncoder];
    [enc setComputePipelineState:p];
    [enc setTexture:tex atIndex:0];
    [enc setBuffer:data offset:0 atIndex:0];
    [enc setBytes:weights length:sizeof(weights) atIndex:1];
    [enc setBytes:&count length:sizeof(count) atIndex:2];
    [enc dispatchThreads:MTLSizeMake(n,1,1) threadsPerThreadgroup:MTLSizeMake(128,1,1)];
    [enc endEncoding];[cb commit];[cb waitUntilCompleted];
    if(cb.error){puts(cb.error.description.UTF8String);return 6;}
    return [[NSData dataWithBytes:data.contents length:data.length] writeToFile:@(argv[2]) atomically:NO]?0:7;
 }
}
