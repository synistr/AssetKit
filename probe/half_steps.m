#import <Metal/Metal.h>
#import <Foundation/Foundation.h>

int main(int argc, char **argv){
 @autoreleasepool {
    id<MTLDevice> device=MTLCreateSystemDefaultDevice();
    if (!device) return 1;
    NSError *err=nil;
    MTLCompileOptions *options=[MTLCompileOptions new];
    options.mathMode=MTLMathModeFast;
    NSString *src=@"#include <metal_stdlib>\n"
      "using namespace metal;\n"
      "kernel void test(device ushort4 *out [[buffer(0)]], uint i [[thread_position_in_grid]]) {\n"
      "   half span=as_type<half>(ushort(i%8192+3850));\n"
      "   half w=span*.5h;\n"
      "   half dist=half(float(w)*(float(int((i/8192)*7+i%7)-896)*(1.f/896)));\n"
      "   half v=saturate((w-dist)/(w+w));\n"
      "   half s=v*v*(3.h-2.h*v);\n"
      "   out[i]=as_type<ushort4>(half4(dist, 1.h/span, v, s));\n"
      "}\n";
    id<MTLLibrary> lib=[device newLibraryWithSource:src options:options error:&err];
    if(!lib){puts(err.description.UTF8String);return 2;}
    id<MTLComputePipelineState> pipe=[device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"test"] error:&err];
    if(!pipe){puts(err.description.UTF8String);return 3;}
    id<MTLCommandQueue> queue=[device newCommandQueue];
    id<MTLCommandBuffer> cb=[queue commandBuffer];
    id<MTLComputeCommandEncoder> enc=[cb computeCommandEncoder];
    size_t count=8192*256;
    id<MTLBuffer> data=[device newBufferWithLength:count*8 options:MTLResourceStorageModeShared];
    [enc setComputePipelineState:pipe];
    [enc setBuffer:data offset:0 atIndex:0];
    [enc dispatchThreads:MTLSizeMake(count,1,1) threadsPerThreadgroup:MTLSizeMake(128,1,1)];
    [enc endEncoding];[cb commit];[cb waitUntilCompleted];
    if(cb.error){puts(cb.error.description.UTF8String);return 4;}
    FILE *f=fopen(argv[1],"wb");fwrite(data.contents,8,count,f);fclose(f);
 }
}
