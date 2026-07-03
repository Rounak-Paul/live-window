struct TerrainVSOut {
    float4 position [[position]];
    float shade;
};

vertex TerrainVSOut terrain_vertex(uint vid [[vertex_id]],
                                   const device float2 *xz [[buffer(0)]],
                                   const device float *prevH [[buffer(1)]],
                                   const device float *targetH [[buffer(2)]],
                                   constant TerrainUniforms &u [[buffer(3)]]) {
    float2 p = xz[vid];
    float h = mix(prevH[vid], targetH[vid], u.heightMix);
    h += 0.010 * sin(u.time * 0.31 + p.x * 5.3 + p.y * 4.1);
    float4 clip = u.mvp * float4(p.x, h, p.y, 1.0);
    float dist = max(clip.w, 0.0001);
    float fog = saturate(exp2(-(dist - 1.7) * 0.85));
    float peak = saturate(h * 2.1);
    TerrainVSOut o;
    o.position = clip;
    o.shade = fog * (0.15 + 0.55 * peak) * (1.0 + u.glowBoost);
    return o;
}

fragment float4 terrain_fragment(TerrainVSOut in [[stage_in]]) {
    float s = in.shade;
    return float4(s, s, s, s);
}
