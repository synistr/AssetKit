#include <metal_stdlib>
#include <metal_interpolate>
using namespace metal;
struct Vertex {
    float4 position [[position]];
    float4 value [[user(s)]];
    uint n [[flat]];
};
struct Sample {
    float4 position [[position]];
    interpolant<float4,interpolation::no_perspective> value [[user(s)]];
    uint n [[flat]];
};
vertex Vertex area(uint i [[vertex_id]],uint index [[instance_id]],device float *table [[buffer(0)]],constant uint &mode [[buffer(1)]]) {
    const float2 square[4]={{1,-1},{-1,-1},{1,1},{-1,1}};
    uint tri=i/3u;
    uint j=i%3u;
    uint k=((mode&1u)?(2u-j):j)+(mode>>1u)%3u;
    float2 xy=square[tri+k%3u];
    float u=table[index];
    float2 pos=xy*float2(u,-u);
    if(mode>=6u) {
        float2 add=mode>=12u ? float2(0,1) : float2(1,0);
        pos=fma(xy, float2(u,-u),add*0x1p-22f);
    }
    return {float4(pos,0,1),float4(xy*.5f,xy*u),index};
}
fragment half4 measure(Sample s [[stage_in]], device float4 *result [[buffer(0)]]) {
    uint2 xy=uint2(s.position.xy)&31u;
    if(xy.x!=xy.y) {
        uint j=s.n*8+(xy.x<xy.y?4:0);
        float2 offset=-float2(xy);
        result[j+0]=s.value.interpolate_at_offset(offset);
        result[j+1]=s.value.interpolate_at_offset(offset+float2(65536,0));
        result[j+2]=s.value.interpolate_at_offset(offset+float2(0,65536));
        result[j+3]=s.value.interpolate_at_center();
    }
    return half4(1);
}
