#import <Metal/Metal.h>
#import <Foundation/Foundation.h>

int main(int argc, char **argv){
 @autoreleasepool {
    id<MTLDevice> device=MTLCreateSystemDefaultDevice();
    if (!device) return 1;
    printf("GPU %s\n",device.name.UTF8String);
    NSError *err=nil;
    MTLCompileOptions *options=[MTLCompileOptions new];
    options.mathMode=MTLMathModeFast;
    NSString *src=@"#include <metal_stdlib>\n"
      "using namespace metal;\n"
      "kernel void test(device ushort4 *out [[buffer(0)]], uint i [[thread_position_in_grid]]) {\n"
      "   half x=as_type<half>(ushort(i%31743+1));\n"
      "   uint h=i*1664525u+1013904223u;\n"
      "   half y=as_type<half>(ushort(((h>>13)%31743u)+1));\n"
      "   half a=as_type<half>(ushort(0x3900+(h%0x1000)));\n"
      "   half b=as_type<half>(ushort(0x3900+((h>>16)%0x1000)));\n"
      "   half2 s=half2(a,b);\n"
      "   half q=dot(s,s);\n"
      "   out[i*3]=as_type<ushort4>(half4(x,rsqrt(x),sqrt(x),1.h/x));\n"
      "   out[i*3+1]=as_type<ushort4>(half4(y,x/y,y/x,rsqrt(q)));\n"
      "   out[i*3+2]=as_type<ushort4>(half4(s,q,normalize(s).x));\n"
      "}\n";
    id<MTLLibrary> lib=[device newLibraryWithSource:src options:options error:&err];
    if(!lib){puts(err.description.UTF8String);return 2;}
    id<MTLComputePipelineState> pipe=[device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"test"] error:&err];
    if(!pipe){puts(err.description.UTF8String);return 3;}
    id<MTLCommandQueue> queue=[device newCommandQueue];
    id<MTLCommandBuffer> cb=[queue commandBuffer];
    id<MTLComputeCommandEncoder> enc=[cb computeCommandEncoder];
    size_t count=8192*64;
    id<MTLBuffer> data=[device newBufferWithLength:count*24 options:MTLResourceStorageModeShared];
    [enc setComputePipelineState:pipe];
    [enc setBuffer:data offset:0 atIndex:0];
    [enc dispatchThreads:MTLSizeMake(count,1,1) threadsPerThreadgroup:MTLSizeMake(128,1,1)];
    [enc endEncoding];[cb commit];[cb waitUntilCompleted];
    if(cb.error){puts(cb.error.description.UTF8String);return 4;}
    FILE *f=fopen(argv[1],"wb");fwrite(data.contents,24,count,f);fclose(f);
 }
}
