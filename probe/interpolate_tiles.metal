#include <metal_stdlib>
using namespace metal;

#include <metal_interpolate>
struct SamplePoint {
    float4 position [[position]];
    float4 coordinate [[user(coords)]];
};
struct Hit {
    float4 position [[position]];
    interpolant<float4, interpolation::no_perspective> coord [[user(coords)]];
};
struct Capture {
    float4 coordinates;
    float4 bary;
    float4 basis;
    float4 coverage;
};
struct Draw {
    float scale;
    float aspect;
    float inset;
    float end;
    float radius;
    float weight;
    float slope;
    float angleScale;
    uint mode;
};
vertex SamplePoint sampleVertices(uint i [[vertex_id]],constant Draw &p [[buffer(0)]],device float4 *corners [[buffer(1)]],device float4 *screen [[buffer(2)]]) {
    const float2 origin[4] = { {0,0}, {1,0}, {1,1}, {0,1} };
    const uint order[10]={4,0,5,1,6,2,7,3,4,0};
    const uint square[4]={0,1,3,2};
    const uint mirror[4]={1,0,2,3};
    uint j=p.inset==0?((p.mode&4u)?mirror[i]:square[i]):order[i];
    float2 q = origin[j%4];
    if (j>=4) {
        float2 offset=float2(p.inset/p.aspect,p.inset);
        q+=select(offset,-offset,q>0.5f);
    }
    float2 pt=fma(q,float2(p.scale,-p.scale),float2(-p.scale*.5f,p.scale*.5f));
    float3 bary=float3(0);bary[i%3]=1;
    float2 local=(q-.5f)*float2(p.aspect,1);
    float2 pixel=float2(p.angleScale,-p.angleScale)*pt;
    corners[i]=float4(local,pixel);
    screen[i]=float4(pt,q);

    float4 attr = (p.mode&3u) == 1 ? float4(bary,1.0f) : float4(local,pixel);
    return {float4(pt,0,1),attr};
}
fragment half4 sampleQuad(Hit v [[stage_in]],constant Draw &p [[buffer(0)]],device Capture *samples [[buffer(1)]],uint id [[primitive_id]]) {
    uint2 pixel = uint2(v.position.xy);
    float2 center = float2(pixel & 31u) + .5f;
    float2 origin = -center;
    if(p.mode>=8)origin+=.5f;
    uint index=pixel.y*1024+pixel.x;
    if ((p.mode&3u) < 2) {
        samples[index].coordinates=v.coord.interpolate_at_center();
        samples[index].bary=v.coord.interpolate_at_offset(origin);
        samples[index].basis=v.coord.interpolate_at_offset(float2(65536,0)+origin);
        samples[index].coverage=v.coord.interpolate_at_offset(float2(0,65536)+origin);
    } else {
        samples[index].coordinates=v.coord.interpolate_at_center();
        samples[index].bary=v.coord.interpolate_at_offset(float2(-.5f,-.5f));
        samples[index].basis=v.coord.interpolate_at_offset(float2(0.f,-.5f));
        samples[index].coverage=v.coord.interpolate_at_offset(float2(-.5f,0.f));
    }
    return half4(1);
}
