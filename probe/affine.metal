#include <metal_stdlib>
#include <metal_interpolate>
using namespace metal;
struct Triangle { float4 position[3]; float4 attribute[3]; };
struct Output {
    float4 position [[position]];
    float4 value [[user(s)]];
    uint n [[flat]];
};
struct Sample {
    float4 position [[position]];
    interpolant<float4, interpolation::no_perspective> value [[user(s)]];
    uint n [[flat]];
};
vertex Output makeVertex(uint i [[vertex_id]],uint n [[instance_id]],device const Triangle *t [[buffer(0)]]) {
    return {t[n].position[i],t[n].attribute[i],n};
}
fragment half4 measure(Sample s [[stage_in]], device float4 *result [[buffer(0)]]) {
    uint2 xy=uint2(s.position.xy)&31u;
    uint row=xy.x+xy.y*16;
    if(row==0){
        result[s.n*16+0]=s.value.interpolate_at_offset(float2(0,0));
        result[s.n*16+1]=s.value.interpolate_at_offset(float2(65536,0));
        result[s.n*16+2]=s.value.interpolate_at_offset(float2(0,65536));
        result[s.n*16+3]=s.value.interpolate_at_offset(float2(1.f,0.f));
        result[s.n*16+4]=s.value.interpolate_at_offset(float2(0.f,1.f));
        result[s.n*16+5]=s.value.interpolate_at_offset(float2(0.5f));
        result[s.n*16+6]=s.value.interpolate_at_offset(float2(31.f,31.f));
        result[s.n*16+7]=s.position;
    }
    if(xy.x==xy.y&&(xy.x&1u)==0)result[s.n*16+8+xy.x/2]=s.value.interpolate_at_center();
    return half4(1);
}
