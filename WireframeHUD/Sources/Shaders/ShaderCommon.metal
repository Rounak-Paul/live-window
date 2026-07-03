#include <metal_stdlib>
using namespace metal;

// Struct layouts mirror WFHShaderTypes.h exactly; the CPU side fills these buffers.

struct TerrainUniforms {
    float4x4 mvp;
    float time;
    float heightMix;
    float glowBoost;
    float pad;
};

struct ScreenUniforms {
    float2 viewportPx;
    float time;
    float scale;
};

struct Particle {
    float2 pos;
    float size;
    float phase;
    float speed;
    float brightness;
};

struct TextVertexIn {
    float2 pos;
    float2 uv;
    float alpha;
    float birth;
    float gray;
    float pad;
};

struct SolidVertexIn {
    float2 pos;
    float4 color;
};

struct FSQOut {
    float4 position [[position]];
    float2 uv;
};

static inline float2 wfh_pixel_to_ndc(float2 p, float2 viewport) {
    return float2(p.x / viewport.x * 2.0 - 1.0, 1.0 - p.y / viewport.y * 2.0);
}

vertex FSQOut fsq_vertex(uint vid [[vertex_id]]) {
    float2 uv = float2((vid << 1) & 2, vid & 2);
    FSQOut o;
    o.position = float4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0);
    o.uv = uv;
    return o;
}
