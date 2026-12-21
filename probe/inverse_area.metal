#include <metal_stdlib>
#include <metal_interpolate>
using namespace metal;
struct Vertex {
    float4 position [[position]];
    float value [[user(s)]];
    uint n [[flat]];
};
struct Sample {
    float4 position [[position]];
    interpolant<float,interpolation::no_perspective> value [[user(s)]];
    uint n [[flat]];
};
vertex Vertex area(uint i [[vertex_id]],uint index [[instance_id]],constant uint& start [[buffer(0)]]) {
    uint n=(index+start)<<1;
    float w=256.f+float((n+511u)>>9)*(1.f/256);
    float z=float((-n)&511u)*(1.f/256);
    float x=192.f+(i==1?w:(i==2?z:0));
    float y=256.f+(i==1?(1.f/256):(i==2?2.f:0));
    return {float4(x*(1.f/512)-1,1-y*(1.f/512),0,1),i==1?.8125f:-.1875f,index};
}
fragment half4 measure(Sample s [[stage_in]], device float *result [[buffer(0)]]) {
    result[s.n]=s.value.interpolate_at_offset(float2(0,0));
    return half4(1);
}
