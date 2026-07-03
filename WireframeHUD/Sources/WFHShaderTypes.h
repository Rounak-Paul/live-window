#ifndef WFH_SHADER_TYPES_H
#define WFH_SHADER_TYPES_H

#include <simd/simd.h>

// CPU-side mirrors of the structs declared in Shaders/ShaderCommon.metal.
// Field order, types and padding must stay byte-identical with the Metal side.

typedef struct {
    matrix_float4x4 mvp;
    float time;
    float heightMix;
    float glowBoost;
    float pad;
} WFHTerrainUniforms;

typedef struct {
    vector_float2 viewportPx;
    float time;
    float scale;
} WFHScreenUniforms;

typedef struct {
    vector_float2 pos;
    float size;
    float phase;
    float speed;
    float brightness;
} WFHParticle;

typedef struct {
    vector_float2 pos;
    vector_float2 uv;
    float alpha;
    float birth;
    float gray;
    float pad;
} WFHTextVertex;

typedef struct {
    vector_float2 pos;
    vector_float4 color;
} WFHSolidVertex;

#endif
