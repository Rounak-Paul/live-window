struct ParticleVSOut {
    float4 position [[position]];
    float brightness;
    float size [[point_size]];
};

vertex ParticleVSOut particle_vertex(uint vid [[vertex_id]],
                                     const device Particle *particles [[buffer(0)]],
                                     constant ScreenUniforms &u [[buffer(1)]]) {
    Particle p = particles[vid];
    float x = fract(p.pos.x + u.time * p.speed * 0.0035);
    ParticleVSOut o;
    o.position = float4(x * 2.0 - 1.0, 1.0 - p.pos.y * 2.0, 0.0, 1.0);
    o.size = p.size * u.scale;
    o.brightness = p.brightness * (0.65 + 0.35 * sin(u.time * 0.5 + p.phase));
    return o;
}

fragment float4 particle_fragment(ParticleVSOut in [[stage_in]],
                                  float2 pc [[point_coord]]) {
    float d = length(pc - 0.5) * 2.0;
    float a = saturate(1.0 - d);
    a = a * a * in.brightness;
    return float4(a, a, a, a);
}
