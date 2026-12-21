#include <metal_stdlib>
using namespace metal;
struct SamplePoint {
    float4 position [[position]];
    float2 local;
    float2 pixel;
};
struct Capture {
    float4 coordinates;
    float4 radius;
    float4 coverage;
    float4 angular;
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
vertex SamplePoint sampleVertices(uint i [[vertex_id]],constant Draw &p [[buffer(0)]]) {
    const float2 origin[4] = { {0,0}, {1,0}, {1,1}, {0,1} };
    float2 q = origin[i%4];
    if (i>=4) {
        float2 offset=float2(p.inset/p.aspect,p.inset);
        q+=select(offset,-offset,q>0.5f);
    }
    float2 pt=fma(q,float2(p.scale,-p.scale),float2(-p.scale*.5f,p.scale*.5f));
    return { float4(pt,0,1), (q-.5f)*float2(p.aspect,1),float2(512,-512)*pt };
}
fragment half4 sampleQuad(SamplePoint v [[stage_in]],constant Draw &p [[buffer(0)]],device Capture *samples [[buffer(1)]]) {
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
    float x=v.pixel.x, y=v.pixel.y;
    float s=(x-copysign(y,x))/max(.0001f,abs(x)+abs(y));
    float b=s*s;
    float phase=x<0?-3.f*M_PI_F/4.f:-M_PI_F/4.f;
    float theta=phase+s*(.992956102f+b*(-.282274455f+b*(.086615875f-.012341008f*b)));
    if (y>=0)theta=-theta;
    if (theta<0)theta+=2.f*M_PI_F;
    float turn=saturate(theta*p.angleScale);
    uint index=uint(v.position.y)*1024+uint(v.position.x);
    samples[index].coordinates=float4(v.local,v.pixel);
    samples[index].radius=float4(r2,r,q,dist);
    samples[index].coverage=float4(stroke,span,float(t),float(soft));
    samples[index].angular=float4(s,theta,turn,float(half(saturate(-dist*p.slope))));
    return half4(soft);
}
