struct TextVSOut {
    float4 position [[position]];
    float2 uv;
    float alpha;
    float gray;
};

vertex TextVSOut text_vertex(uint vid [[vertex_id]],
                             const device TextVertexIn *verts [[buffer(0)]],
                             constant ScreenUniforms &u [[buffer(1)]]) {
    TextVertexIn v = verts[vid];
    TextVSOut o;
    o.position = float4(wfh_pixel_to_ndc(v.pos, u.viewportPx), 0.0, 1.0);
    float boost = (v.birth > 0.0) ? exp(-max(u.time - v.birth, 0.0) * 2.4) * 0.8 : 0.0;
    o.alpha = saturate(v.alpha * (1.0 + boost));
    o.gray = min(v.gray * (1.0 + boost * 0.4), 1.0);
    o.uv = v.uv;
    return o;
}

fragment float4 text_fragment(TextVSOut in [[stage_in]],
                              texture2d<float> atlas [[texture(0)]]) {
    constexpr sampler s(mag_filter::linear, min_filter::linear);
    float g = atlas.sample(s, in.uv).r;
    float a = g * in.alpha;
    float c = in.gray * a;
    return float4(c, c, c, a);
}

struct SolidVSOut {
    float4 position [[position]];
    float4 color;
};

vertex SolidVSOut solid_vertex(uint vid [[vertex_id]],
                               const device SolidVertexIn *verts [[buffer(0)]],
                               constant ScreenUniforms &u [[buffer(1)]]) {
    SolidVertexIn v = verts[vid];
    SolidVSOut o;
    o.position = float4(wfh_pixel_to_ndc(v.pos, u.viewportPx), 0.0, 1.0);
    o.color = v.color;
    return o;
}

fragment float4 solid_fragment(SolidVSOut in [[stage_in]]) {
    return float4(in.color.rgb * in.color.a, in.color.a);
}
