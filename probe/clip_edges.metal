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
inline float2 rotateProbe(float2 p, uint k) {
    if(k&1u)p.x=-p.x;
    return k&2u?p.yx:p;
}
vertex Vertex area(uint v [[vertex_id]],uint index [[instance_id]],device float *table [[buffer(0)]],constant uint &mode [[buffer(1)]]) {
    uint i=(mode&4u)?(v==2?2:1-v):v;
    uint scene=mode/8u;
    float u=table[index];
    float2 a,b,c;
    if(scene==0u){
        a=float2(-u,-.75f);
        b=float2(.5f,-.75f);
        c=float2(-u,-.75f+.25f*(u+.5f));
    }else if(scene==1u){
        a=float2(-u,-.75f);
        b=float2(u,-.75f);
        c=float2(-u,.75f);
    }else {
        a=float2(-u,-u);
        b=float2(u,-u);
        c=float2(u,u);
    }
    float2 p=(i==0?a:(i==1?b:c));
    float4 w;
    if(scene<2u)w=float4(i==1?0.f:1.f,i==1?1.f:0.f,i==1?.5f:-.5f,p.x);
    else w=float4(i==0?1.f:0.f,i==1?1.f:0.f,i==2?1.f:0.f,scene==2u?(i==0?-.5f:.5f):(i==2?.5f:-.5f));
    float2 xy=rotateProbe(p,mode);
    return {float4(xy.x,-xy.y,0.f,1.f),w,index};
}
fragment half4 measure(Sample s [[stage_in]], device float4 *result [[buffer(0)]],constant uint &mode [[buffer(1)]]) {
    uint scene=mode/8u;
    float2 a=float2(-1.5f,scene<2u?-.75f:-1.5f);
    float2 b=float2(scene==0u?.5f:1.5f,a.y);
    float2 c=scene<2u?float2(0,-.75f):float2(1.5f);
    float2 o=float2(512.5f)-s.position.xy;
    float2 pa=o+512*rotateProbe(a,mode);
    float2 pb=o+512*rotateProbe(b,mode);
    float2 pc=o+512*rotateProbe(c,mode);
    float2 d=rotateProbe(float2(65536,0),mode);
    float2 e=rotateProbe(float2(0,65536),mode);
    uint j=s.n*6;
    result[j+0]=s.value.interpolate_at_offset(pa);
    result[j+1]=s.value.interpolate_at_offset(pb);
    result[j+2]=s.value.interpolate_at_offset(pc);
    result[j+3]=s.value.interpolate_at_offset(pc+d);
    result[j+4]=s.value.interpolate_at_offset(pc+e);
    result[j+5]=s.value.interpolate_at_center();
    return half4(1);
}
