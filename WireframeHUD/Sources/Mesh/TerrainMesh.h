#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

NS_ASSUME_NONNULL_BEGIN

/// The hero wireframe terrain: a grid whose row amplitudes come from a rolling
/// history of live system-activity samples, blended with fractal noise for
/// organic detail. Newest data extrudes at the near edge and recedes with age.
///
/// Height buffers are replaced (never mutated in place) on each pushSample:,
/// so in-flight GPU frames keep reading the buffers they encoded.
/// Main-thread only.
@interface TerrainMesh : NSObject

@property (nonatomic, readonly) id<MTLBuffer> xzBuffer;
@property (nonatomic, readonly) id<MTLBuffer> prevHeightBuffer;
@property (nonatomic, readonly) id<MTLBuffer> targetHeightBuffer;
@property (nonatomic, readonly) id<MTLBuffer> indexBuffer;
@property (nonatomic, readonly) NSUInteger indexCount;
@property (nonatomic, readonly) NSUInteger columns;
@property (nonatomic, readonly) NSUInteger rows;

/// Builds the static grid and seeds the history with a low noise baseline so
/// the terrain is visible before real telemetry arrives.
- (instancetype)initWithDevice:(id<MTLDevice>)device;

/// Shifts `activity` (0..1) into the rolling history and recomputes the target
/// height field. The previous field is frozen at its currently displayed state
/// so the GPU can interpolate smoothly toward the new one.
- (void)pushSample:(float)activity;

/// Interpolation factor (0..1, smoothstepped) between the previous and target
/// height fields at time `now` (CACurrentMediaTime clock).
- (float)heightMixAtTime:(double)now;

@end

NS_ASSUME_NONNULL_END
