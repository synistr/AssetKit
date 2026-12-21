#include <metal_stdlib>
using namespace metal;
struct Point {
    float4 position [[position]];
    float2 local;
};
vertex Point project(uint i [[vertex_id]],constant float4 &map [[buffer(0)]]) {
    const float2 strip[4]={{1,0},{0,0},{1,1},{0,1}};
    float2 q=strip[i];
    float2 p=fma(q,float2(map.x),float2(map.y))*float2(1,-1);
    return {float4(p,0,1),(q-.5f)*float2(map.z,1)};
}
fragment half4 sampleSquare(Point p [[stage_in]],constant float4 &map [[buffer(0)]],device float4 *values [[buffer(1)]]) {
    uint2 xy=uint2(p.position.xy);
    float d=length(p.local)-map.w;
    half w=half(fwidth(d));
    half t=half(saturate(.5f-d/float(w)));
    half a=t*t*(half(3)-half(2)*t);
    if(xy.x<1024 && xy.y<1024)values[xy.y*1024+xy.x]=float4(p.local,d,float(a));
    return half4(1);
}
