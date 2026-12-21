#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
#include <math.h>
#include <stdint.h>
static int diff(float a, float b) {
    union {float f; uint32_t b;} x={a}, y={b};
    return (int)(x.b-y.b);
}
int main(int argc, char **argv){
 @autoreleasepool {
  setbuf(stdout,NULL);
  NSError *err=nil;
  id<MTLDevice> device=MTLCreateSystemDefaultDevice();
  if(!device)return 1;
  printf("Device %s\n",device.name.UTF8String);
  id<MTLCommandQueue> queue=[device newCommandQueue];
  NSString *path=@(argv[1]);
  NSString *src=@"#include <metal_stdlib>\nusing namespace metal;\n"
      "kernel void test(device float4 *result [[buffer(0)]],constant uint &base [[buffer(1)]],uint i [[thread_position_in_grid]]){"
      "float x=as_type<float>(0x3f800000u+base+i);"
      "result[i]=float4(1.f/x,rsqrt(x),sqrt(x),x*rsqrt(x));}\n";
  MTLCompileOptions *opts=[MTLCompileOptions new];
  opts.mathMode=MTLMathModeFast;
  id<MTLLibrary> lib=[device newLibraryWithSource:src options:opts error:&err];
  if(!lib){puts(err.description.UTF8String);return 2;}
  id<MTLComputePipelineState> program=[device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"test"] error:&err];
  if(!program){puts(err.description.UTF8String);return 3;}
  const unsigned length=1u<<20;
  id<MTLBuffer> data=[device newBufferWithLength:16*length options:MTLResourceStorageModeShared];
  FILE *fp=fopen([[path stringByAppendingPathComponent:@"differences.i8"] fileSystemRepresentation],"wb");
  if(!fp)return 4;
  int hist[4][17]={0};
  int8_t *delta=calloc(length,4);
  for(unsigned base=0;base<(1u<<24);base+=length)@autoreleasepool{
    id<MTLCommandBuffer> cb=[queue commandBuffer];
    id<MTLComputeCommandEncoder> enc=[cb computeCommandEncoder];
    [enc setComputePipelineState:program];
    [enc setBuffer:data offset:0 atIndex:0];
    [enc setBytes:&base length:sizeof(base) atIndex:1];
    [enc dispatchThreads:MTLSizeMake(length,1,1) threadsPerThreadgroup:MTLSizeMake(256,1,1)];
    [enc endEncoding];[cb commit];[cb waitUntilCompleted];
    if(cb.error){puts(cb.error.description.UTF8String);return 5;}
    float *p=data.contents;
    for(unsigned i=0;i<length;i++){
        union {uint32_t b; float f;} x={0x3f800000+base+i};
        double b=x.f;
        float z[]={1./b,1./sqrt(b),sqrt(b),p[4*i+1]*x.f};
        for(int j=0;j<4;j++){
            int d=diff(p[4*i+j],z[j]);
            if(d < -8 || d > 8){printf("out of range %d %u %d\n",j,base+i,d);return 6;}
            hist[j][d+8]++;
            delta[j*length+i]=d;
        }
    }
    fwrite(delta,1,4*length,fp);
  }
  for(int j=0;j<4;j++){
    printf("reference %d:",j);
    for(int k=0;k<17;k++)if(hist[j][k])printf(" %+d=%d",k-8,hist[j][k]);
    puts("");
  }
  free(delta);
  fclose(fp);
 }
}
