#include <metal_stdlib>
using namespace metal;
kernel void filterTest(texture2d<half> src [[texture(0)]], device float4 *result [[buffer(0)]],
                       constant float2 *taps [[buffer(1)]], constant int &count [[buffer(2)]],
                       uint i [[thread_position_in_grid]]) {
    constexpr sampler lin(coord::pixel, filter::linear, address::clamp_to_edge);
    float2 pos = float2(i%1026,i/1026)+0.5f;
    float accum=0.f, grouped=0.f, exact=0.f;
    float4 a=0,b=0;
    for(int j=0;j<count;j++){
        float2 delta=float2(taps[j].x,0.f);
        float weight=taps[j].y;
        float l=src.sample(lin,pos-delta).r;
        float r=src.sample(lin,pos+delta).r;
        a[j]=l;b[j]=r;
        accum+=l*weight;
        accum+=r*weight;
        grouped+=(r+l)*weight;
        exact=fma(l,weight,exact);
        exact=fma(r,weight,exact);
    }
    result[i*3]=a;result[i*3+1]=b;result[i*3+2]=float4(accum,grouped,exact,float(half(accum)));
}
