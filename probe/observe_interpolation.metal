#include <metal_stdlib>
using namespace metal;
struct SamplePoint {
    float4 position [[position]];
    float2 local;
    float2 pixel;
    float3 weight;
    float2 linear [[center_no_perspective]];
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
};
vertex SamplePoint sampleVertices(uint i [[vertex_id]],constant Draw &p [[buffer(0)]],device float4 *corners [[buffer(1)]],device float4 *screen [[buffer(2)]]) {
    const float2 origin[4] = { {0,0}, {1,0}, {1,1}, {0,1} };
    const uint order[10]={4,0,5,1,6,2,7,3,4,0};
    const uint square[4]={0,1,3,2};
    uint j=p.inset==0?square[i]:order[i];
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
    return { float4(pt,0,1),local,pixel,bary,local };
}
fragment half4 sampleQuad(SamplePoint v [[stage_in]],constant Draw &p [[buffer(0)]],device Capture *samples [[buffer(1)]],uint id [[primitive_id]],float3 coords [[barycentric_coord,center_perspective]]) {
    float2 delta=abs(v.local)-p.end;
    float2 pt=max(delta,0.0f);
    float r2=dot(pt,pt);
    float r=sqrt(r2);
    float side=min(pt.x,pt.y);
    float far=max(pt.x,pt.y)+.25f*max(p.radius-r,0.0f);
    float q=side/dot(float2(.361f,.639f),float2(side,far));
    float bias=q*(q*q)*((1.346025f-.53841f*q)*q-.89735f);
    float dist=min(0.0f,max(delta.x,delta.y))+(r+p.radius*bias)-p.radius;
    float stroke=p.weight>0?abs(dist)-p.weight:dist;
    float span=fwidth(stroke);
    half w=half(span)*0.5h;
    half t=saturate((w-half(stroke))/(w+w));
    half soft=(t*t)*(3.h-2.h*t);
    uint index=uint(v.position.y)*1024+uint(v.position.x);
    samples[index].coordinates=float4(v.local,v.pixel);
    samples[index].bary=float4(coords,float(id));
    samples[index].basis=float4(v.weight,v.linear.x);
    samples[index].coverage=float4(stroke,span,float(t),float(soft));
    return half4(soft);
}
