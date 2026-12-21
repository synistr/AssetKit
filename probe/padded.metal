#include <metal_stdlib>
using namespace metal;
struct Point {
    float4 position [[position]];
    float2 local;
};
vertex Point square(uint i [[vertex_id]],constant float2 &map [[buffer(0)]]) {
    const float2 strip[4]={{1,0},{0,0},{1,1},{0,1}};
    float2 q=strip[i];
    float2 p=fma(q,float2(map.x),float2(map.y))*float2(1,-1);
    return {float4(p,0,1),q-.5f};
}
fragment half4 sampleSquare(Point p [[stage_in]],device float2 *values [[buffer(0)]]) {
    uint2 xy=uint2(p.position.xy);
    if(xy.x<602 && xy.y<602)values[xy.y*602+xy.x]=p.local;
    return half4(1);
}
