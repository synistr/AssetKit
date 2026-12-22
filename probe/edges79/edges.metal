#include <metal_stdlib>
using namespace metal;
struct Sample { float4 endpoints; float4 pixel; };
struct Edge {
    float4 position [[position]];
    float size [[point_size]];
    float2 y;
    float2 pixel;
    float slope;
    float intercept;
    float direction;
};
vertex Edge edgeVertex(device const Sample* samples [[buffer(0)]], constant uint& accumulate [[buffer(1)]],
                       uint i [[vertex_id]]) {
    Sample item = samples[i];
    uint j = accumulate ? uint(item.pixel.z) : i;
    float2 p = item.endpoints.xy, q = item.endpoints.zw, delta = q-p;
    float slope = delta.x / delta.y;
    Edge v;
    v.position = float4((float(j % 256)+.5f)/128.f-1.f,1.f-(float(j / 256)+.5f)/32.f,0.f,1.f);
    v.size = 1.f;
    v.y = float2(min(p.y,q.y),max(p.y,q.y));
    v.pixel = item.pixel.xy;
    v.slope = slope;
    v.intercept = fma(-p.y,slope,p.x);
    v.direction = delta.y > 0.f ? 1.f:-1.f;
    return v;
}
inline float3 evaluateEdge(Edge v) {
    float2 y = float2(max(v.pixel.y,v.y.x),min(v.pixel.y+1.f,v.y.y));
    float2 x = y*v.slope + (v.intercept-v.pixel.x);
    float2 clamped = saturate(x);
    float dx = x.y-x.x, span = saturate(y.y-y.x);
    float area = fma(-clamped.y,span,span);
    if (dx != 0.f)
        area += span*((clamped.y-clamped.x)*(.5f*(clamped.x+clamped.y)-x.x))/dx;
    return float3(x,area*v.direction);
}
struct Result { float4 equation [[color(0)]]; float4 area [[color(1)]]; };
fragment Result details(Edge v [[stage_in]]) {
    float3 terms=evaluateEdge(v);
    Result r;
    r.equation = float4(v.slope,v.intercept,terms.xy);
    r.area = float4(terms.z,0.f,0.f,1.f);
    return r;
}
fragment float2 sumEdges(Edge v [[stage_in]]) {
    return float2(0.f,evaluateEdge(v).z);
}
