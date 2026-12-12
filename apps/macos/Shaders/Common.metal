#include <metal_stdlib>
using namespace metal;
float sat(float x) { return saturate(x); }
float hash21(float2 p) {
    float3 q = fract(float3(p.xyx)*float3(0.1031,0.1030,0.0973));
    q += dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float noise2(float2 p) {
    float2 i=floor(p), f=fract(p);
    f = f*f*(3.0-2.0*f);
    return mix(mix(hash21(i),hash21(i+float2(1,0)),f.x),
               mix(hash21(i+float2(0,1)),hash21(i+1),f.x),f.y);
}
struct Camera {
    float4x4 vp, lightVP, inv;
    float4 eye, sun, shallow, deep, key;
    float4 water;    // time, current, clarity, caustic intensity
    float4 features; // rays, shadows, quality, exposure
    float4 viewport, tank, studio, mirror, environment; // width, height, dust count, bubbles
    float4 shell; // outer half width, bottom, rim, outer half depth
};
struct Spot { float4x4 matrix; float4 source, direction, color; };
struct Transform { float4x4 model; float4 params; float4 motion; float4 gait; };
struct MeshVertex { float3 p, n; float2 uv; float4 data; };
