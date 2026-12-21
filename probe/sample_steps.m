#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
int main(int argc,char **argv){
 @autoreleasepool {
    NSError *err=nil;
    id<MTLDevice> d=MTLCreateSystemDefaultDevice();
    if(!d)return 1;
    NSString *src=[NSString stringWithContentsOfFile:@(argv[2]) encoding:NSUTF8StringEncoding error:&err];
    if(!src){puts(err.description.UTF8String);return 2;}
    id<MTLLibrary> lib=[d newLibraryWithSource:src options:nil error:&err];
    if(!lib){puts(err.description.UTF8String);return 3;}
    id<MTLComputePipelineState> p=[d newComputePipelineStateWithFunction:[lib newFunctionWithName:@"sampleTest"] error:&err];
    if(!p){puts(err.description.UTF8String);return 4;}
    BOOL wide=argc>3&&strcmp(argv[3],"wide")==0;
    BOOL bytes=argc>3&&!wide;
    MTLPixelFormat format=bytes?MTLPixelFormatRGBA8Unorm:MTLPixelFormatRG16Float;
    MTLTextureDescriptor *desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:256 height:256 mipmapped:NO];
    desc.storageMode=MTLStorageModeShared;
    id<MTLTexture> tex=[d newTextureWithDescriptor:desc];
    if(!tex)return 5;
    __fp16 *samples=malloc(256*256*4);
    uint32_t seed=817;
    for(int i=0;i<256*256;i++){
        seed=1664525u*seed+1013904223u;
        if(bytes){
            uint8_t *pixel=(uint8_t*)samples+4*i;
            pixel[0]=seed>>24;pixel[1]=i&255;
            pixel[2]=seed>>16;pixel[3]=255;
            continue;
        }
        if(wide) {
            uint16_t *bits=(uint16_t *)samples;
            bits[2*i]=(seed&0x8000)|(seed%0x7bff);
            bits[2*i+1]=((seed>>16)&0x8000)|((seed>>16)&0x3ff);
            continue;
        }
        samples[i*2]=(float)(seed>>8)/16777216.f-.5f;
        samples[i*2+1]=((float)(seed&255)-128.f)/128.f*(1.f/1024.f);
    }
    [tex replaceRegion:MTLRegionMake2D(0,0,256,256) mipmapLevel:0 withBytes:samples bytesPerRow:1024];
    unsigned n=65536*4;
    id<MTLBuffer> data=[d newBufferWithLength:n*80 options:MTLResourceStorageModeShared];
    id<MTLCommandQueue> queue=[d newCommandQueue];
    id<MTLCommandBuffer> cb=[queue commandBuffer];
    id<MTLComputeCommandEncoder> enc=[cb computeCommandEncoder];
    [enc setComputePipelineState:p];
    [enc setTexture:tex atIndex:0];[enc setTexture:tex atIndex:1];
    [enc setBuffer:data offset:0 atIndex:0];
    [enc dispatchThreadgroups:MTLSizeMake(n/128,1,1) threadsPerThreadgroup:MTLSizeMake(128,1,1)];
    [enc endEncoding];[cb commit];[cb waitUntilCompleted];
    if(cb.error){puts(cb.error.description.UTF8String);return 6;}
    FILE *f=fopen(argv[1],"wb");
    if(!f)return 7;
    fwrite(samples,4,256*256,f);
    fwrite(data.contents,80,n,f);
    fclose(f);
    free(samples);
 }
}
