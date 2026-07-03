fragment float4 post_threshold(FSQOut in [[stage_in]],
                               texture2d<float> src [[texture(0)]]) {
    constexpr sampler s(mag_filter::linear, min_filter::linear);
    float3 c = src.sample(s, in.uv).rgb;
    float lum = max(c.r, max(c.g, c.b));
    float t = saturate((lum - 0.30) * 1.9);
    return float4(c * t, 1.0);
}

fragment float4 post_blur(FSQOut in [[stage_in]],
                          texture2d<float> src [[texture(0)]],
                          constant float2 &dir [[buffer(0)]]) {
    constexpr sampler s(mag_filter::linear, min_filter::linear, address::clamp_to_edge);
    const float w[5] = {0.227027, 0.194594, 0.121621, 0.054054, 0.016216};
    float3 c = src.sample(s, in.uv).rgb * w[0];
    for (int i = 1; i < 5; i++) {
        c += src.sample(s, in.uv + dir * float(i)).rgb * w[i];
        c += src.sample(s, in.uv - dir * float(i)).rgb * w[i];
    }
    return float4(c, 1.0);
}

fragment float4 post_composite(FSQOut in [[stage_in]],
                               texture2d<float> scene [[texture(0)]],
                               texture2d<float> bloom [[texture(1)]],
                               constant float &intensity [[buffer(0)]]) {
    constexpr sampler s(mag_filter::linear, min_filter::linear);
    float3 c = scene.sample(s, in.uv).rgb + bloom.sample(s, in.uv).rgb * intensity;
    return float4(c, 1.0);
}
