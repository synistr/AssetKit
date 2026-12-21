#import <Metal/Metal.h>
#import <Foundation/Foundation.h>

// Compare exponents without doing any arithmetic on the CPU reference.
int main(int argc, char **argv){
 @autoreleasepool {
    id<MTLDevice> device=MTLCreateSystemDefaultDevice();
    if (!device) return 1;
    NSError *err=nil;
    MTLCompileOptions *options=[MTLCompileOptions new];
    options.mathMode=MTLMathModeFast;
    NSString *src=@"#include <metal_stdlib>\nusing namespace metal;\n"
      "kernel void test(device uint4 *out [[buffer(0)]], uint i [[thread_position_in_grid]]) {\n"
      "  uint group=(i>>6)&3; uint e=(i>>8)+1;\n"
      "  uint m=group==0?0x09f038:group==1?0x7fe000:group==2?0x3a18e3:0x42c317;\n"
      "  float x=as_type<float>((e<<23)+(m+(i&63)-32));\n"
      "  out[i]=as_type<uint4>(float4(x,rsqrt(x),sqrt(x),1.f/x));\n"
      "}\n";
    id<MTLLibrary> lib=[device newLibraryWithSource:src options:options error:&err];
    if(!lib){puts(err.description.UTF8String);return 2;}
    id<MTLComputePipelineState> pipe=[device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"test"] error:&err];
    if(!pipe){puts(err.description.UTF8String);return 3;}
    id<MTLCommandQueue> queue=[device newCommandQueue];
    id<MTLCommandBuffer> cb=[queue commandBuffer];
    id<MTLComputeCommandEncoder> enc=[cb computeCommandEncoder];
    size_t count=254*256;
    id<MTLBuffer> data=[device newBufferWithLength:count*16 options:MTLResourceStorageModeShared];
    [enc setComputePipelineState:pipe];[enc setBuffer:data offset:0 atIndex:0];
    [enc dispatchThreads:MTLSizeMake(count,1,1) threadsPerThreadgroup:MTLSizeMake(128,1,1)];
    [enc endEncoding];[cb commit];[cb waitUntilCompleted];
    if(cb.error){puts(cb.error.description.UTF8String);return 4;}
    FILE *f=fopen(argv[1],"wb");fwrite(data.contents,16,count,f);fclose(f);
 }
}
