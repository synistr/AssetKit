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
    // Place the left clip edge exactly two units from the right vertex.
    // The chosen output is the weight of the two left vertices there.
    float x=as_type<float>(0x40000000u|(index+start));
    float2 p=float2(i==1?.5f:.5f-x,-.75f+(i==2?.25f*x:0.f));
    return {float4(p.x,-p.y,0.f,1.f),i==1?0.f:1.f,index};
}
fragment half4 measure(Sample s [[stage_in]], device float *result [[buffer(0)]]) {
    result[s.n]=s.value.interpolate_at_offset(float2(-256,0));
    return half4(1);
}
