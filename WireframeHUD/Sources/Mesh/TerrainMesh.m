#import "TerrainMesh.h"
#import <QuartzCore/QuartzCore.h>
#include <simd/simd.h>
#include "Noise.h"

enum { kCols = 110, kRows = 90 };
static const float kExtentX = 1.55f;
static const float kZNear = 1.15f;
static const float kZFar = -1.35f;
static const float kHeightScale = 0.72f;
static const double kTransitionSeconds = 1.6;

static inline float smoothstepf(float e0, float e1, float x) {
    float t = fminf(fmaxf((x - e0) / (e1 - e0), 0.0f), 1.0f);
    return t * t * (3.0f - 2.0f * t);
}

@implementation TerrainMesh {
    id<MTLDevice> _device;
    float _history[kRows];
    float *_prev;
    float *_target;
    float _scroll;
    double _lastPush;
}

- (instancetype)initWithDevice:(id<MTLDevice>)device {
    self = [super init];
    if (!self) return nil;
    _device = device;
    _columns = kCols;
    _rows = kRows;
    _prev = calloc(kCols * kRows, sizeof(float));
    _target = calloc(kCols * kRows, sizeof(float));
    _scroll = 0.0f;
    for (NSUInteger r = 0; r < kRows; r++) {
        _history[r] = 0.12f + 0.28f * wfh_fbm2((float)r * 0.21f, 7.7f, 3);
    }
    [self buildStaticBuffers];
    [self computeTargetField:_target];
    memcpy(_prev, _target, kCols * kRows * sizeof(float));
    _prevHeightBuffer = [self bufferFromHeights:_prev];
    _targetHeightBuffer = [self bufferFromHeights:_target];
    _lastPush = CACurrentMediaTime() - kTransitionSeconds;
    return self;
}

- (void)dealloc {
    free(_prev);
    free(_target);
}

- (void)buildStaticBuffers {
    vector_float2 *xz = malloc(kCols * kRows * sizeof(vector_float2));
    for (NSUInteger r = 0; r < kRows; r++) {
        float z = kZNear + (kZFar - kZNear) * (float)r / (float)(kRows - 1);
        for (NSUInteger c = 0; c < kCols; c++) {
            float x = -kExtentX + 2.0f * kExtentX * (float)c / (float)(kCols - 1);
            xz[r * kCols + c] = (vector_float2){x, z};
        }
    }
    _xzBuffer = [_device newBufferWithBytes:xz
                                     length:kCols * kRows * sizeof(vector_float2)
                                    options:MTLResourceStorageModeShared];
    free(xz);

    NSUInteger lineCount = kRows * (kCols - 1) + kCols * (kRows - 1);
    uint32_t *idx = malloc(lineCount * 2 * sizeof(uint32_t));
    NSUInteger n = 0;
    for (NSUInteger r = 0; r < kRows; r++) {
        for (NSUInteger c = 0; c + 1 < kCols; c++) {
            idx[n++] = (uint32_t)(r * kCols + c);
            idx[n++] = (uint32_t)(r * kCols + c + 1);
        }
    }
    for (NSUInteger c = 0; c < kCols; c++) {
        for (NSUInteger r = 0; r + 1 < kRows; r++) {
            idx[n++] = (uint32_t)(r * kCols + c);
            idx[n++] = (uint32_t)((r + 1) * kCols + c);
        }
    }
    _indexCount = n;
    _indexBuffer = [_device newBufferWithBytes:idx
                                        length:n * sizeof(uint32_t)
                                       options:MTLResourceStorageModeShared];
    free(idx);
}

- (id<MTLBuffer>)bufferFromHeights:(const float *)heights {
    return [_device newBufferWithBytes:heights
                                length:kCols * kRows * sizeof(float)
                               options:MTLResourceStorageModeShared];
}

- (void)computeTargetField:(float *)field {
    for (NSUInteger r = 0; r < kRows; r++) {
        float amp = _history[r];
        for (NSUInteger c = 0; c < kCols; c++) {
            float u = (float)c / (float)(kCols - 1);
            float edge = smoothstepf(0.0f, 0.14f, u) * smoothstepf(1.0f, 0.86f, u);
            float n = wfh_fbm2((float)c * 0.060f + 11.3f, (float)r * 0.075f + _scroll, 4);
            field[r * kCols + c] = amp * (0.15f + 0.85f * n) * edge * kHeightScale;
        }
    }
}

- (void)pushSample:(float)activity {
    double now = CACurrentMediaTime();
    float mixNow = [self heightMixAtTime:now];
    for (NSUInteger i = 0; i < kCols * kRows; i++) {
        _prev[i] = _prev[i] + (_target[i] - _prev[i]) * mixNow;
    }
    memmove(&_history[1], &_history[0], (kRows - 1) * sizeof(float));
    _history[0] = fminf(fmaxf(activity, 0.0f), 1.0f);
    _scroll += 0.16f;
    [self computeTargetField:_target];
    _prevHeightBuffer = [self bufferFromHeights:_prev];
    _targetHeightBuffer = [self bufferFromHeights:_target];
    _lastPush = now;
}

- (float)heightMixAtTime:(double)now {
    double t = (now - _lastPush) / kTransitionSeconds;
    if (t <= 0.0) return 0.0f;
    if (t >= 1.0) return 1.0f;
    float f = (float)t;
    return f * f * (3.0f - 2.0f * f);
}

@end
