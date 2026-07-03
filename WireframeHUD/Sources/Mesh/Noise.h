#ifndef WFH_NOISE_H
#define WFH_NOISE_H

/// Classic 2D Perlin gradient noise. Returns a value in [-1, 1].
float wfh_perlin2(float x, float y);

/// Fractal sum of `octaves` Perlin octaves (lacunarity 2, gain 0.5),
/// normalized to [0, 1].
float wfh_fbm2(float x, float y, int octaves);

#endif
