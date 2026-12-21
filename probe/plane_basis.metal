#include <metal_stdlib>
using namespace metal;
struct Vertex {
    float4 position [[position]];
    float4 test;
    float4 other [[center_no_perspective]];
    float4 basis;
};
struct Measurement {
    float4 test;
    float4 other;
    float4 basis;
    float4 meta;
};
struct Triangle {
    float4 pos[3];
    float4 attr[3];
};
vertex Vertex basicVertex(uint i [[vertex_id]],constant Triangle &p [[buffer(0)]]) {
    float4 seq=float4(0.f);
    seq[i]=1;
    seq.w=1;
    return {p.pos[i],p.attr[i],p.attr[i],seq};
}
fragment half4 basicFragment(Vertex v [[stage_in]], device Measurement *dst [[buffer(0)]]) {
    uint2 xy=uint2(v.position.xy);
    uint index=xy.x+128*xy.y;
    dst[index].test=v.test;
    dst[index].other=v.other;
    dst[index].basis=v.basis;
    dst[index].meta=v.position;
    return half4(1);
}
