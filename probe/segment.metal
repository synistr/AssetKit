#include <metal_stdlib>
using namespace metal;
struct SamplePoint {
    float4 position [[position]];
    float2 point;
};
struct Box {
    float2 dx, dy, start, radius;
    float aspect, inset;
};
vertex SamplePoint segment(uint id [[vertex_id]],constant Box &b [[buffer(0)]]) {
    const uint order[10]={4,0,5,1,6,2,7,3,4,0};
    const float2 square[4]={{0,0},{1,0},{1,1},{0,1}};
    uint i=order[id];
    float2 q=square[i%4];
    if(i>3)q+=(1.f-2.f*q)*float2(b.inset/b.aspect,b.inset);
    float2 p=fma(q.xx,b.dx,fma(q.yy,b.dy,b.start));
    return {float4(p,0,1),(q-0.5f)*float2(b.aspect,1)};
}
fragment half4 measureSegment(SamplePoint s [[stage_in]],constant Box &b [[buffer(0)]],device float4 *data [[buffer(1)]]) {
    uint2 xy=uint2(s.position.xy);
    float2 v=abs(s.point)-b.radius;
    float d=max(v.x,v.y);
    half width=half(fwidth(d));
    float t=.5f-d/float(width);
    float h=float(half(saturate(t)));
    if(xy.x<632 && xy.y<632)data[xy.y*632+xy.x]=float4(s.point,float(width),h);
    return half4(1);
}
