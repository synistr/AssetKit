#include <metal_stdlib>
using namespace metal;
kernel void sampleTest(texture2d<half> a [[texture(0)]], texture2d<float> b [[texture(1)]],
                       device float4 *result [[buffer(0)]], uint index [[thread_position_in_grid]]) {
    constexpr sampler lin(coord::pixel, filter::linear, address::clamp_to_edge);
    constexpr sampler nlin(coord::normalized, filter::linear, address::clamp_to_edge);
    uint h=(index*747796405u)+2891336453u;
    h=((h>>((h>>28u)+4u))^h)*277803737u;
    h=(h>>22u)^h;
    uint2 at=uint2((h>>8)&255,h&255);
    float2 pos=float2(at)+.5;
    float2 off=float2(index&65535,h>>16)*(1.f/65536);
    float2 x=pos+float2(off.x,0.f);
    float2 y=pos+off;
    float2 z=y/256.f;
    float2 u=pos-float2(off.x,0.f);
    result[index*5]=float4(pos,off);
    result[index*5+1]=float4(float2(a.sample(lin,x).rg),b.sample(lin,x).rg);
    result[index*5+2]=float4(float2(a.sample(lin,y).rg),b.sample(lin,y).rg);
    result[index*5+3]=float4(float2(a.sample(nlin,z).rg),b.sample(nlin,z).rg);
    result[index*5+4]=float4(float2(a.sample(lin,u).rg),b.sample(lin,u).rg);
}
