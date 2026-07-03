#import <Cocoa/Cocoa.h>
#import <Metal/Metal.h>

NS_ASSUME_NONNULL_BEGIN

typedef struct {
    float u0, v0, u1, v1;
} WFHGlyphUV;

/// A monospace glyph atlas rasterized once with Core Text (SF Mono, falling
/// back to Menlo per glyph) into a single-channel Metal texture. Covers ASCII
/// plus the box-drawing / block / arrow ranges a terminal commonly emits.
///
/// All metrics are in pixels at `fontPixelSize`; consumers scale quads by
/// (renderSizePx / fontPixelSize). Each atlas cell carries `cellPad` px of
/// bleed on every side, so a glyph quad is larger than its advance:
/// x -= cellPad*k, quad size = (cellWidth x cellHeight) * k.
@interface GlyphAtlas : NSObject

@property (nonatomic, readonly) id<MTLTexture> texture;
@property (nonatomic, readonly) CGFloat fontPixelSize;
@property (nonatomic, readonly) CGFloat advance;
@property (nonatomic, readonly) CGFloat ascent;
@property (nonatomic, readonly) CGFloat descent;
@property (nonatomic, readonly) CGFloat lineHeight;
@property (nonatomic, readonly) CGFloat cellPad;
@property (nonatomic, readonly) CGFloat cellWidth;
@property (nonatomic, readonly) CGFloat cellHeight;

- (instancetype)initWithDevice:(id<MTLDevice>)device;

/// Looks up texture coordinates for a Unicode scalar. Returns NO for scalars
/// outside the atlas (callers should advance the pen and draw nothing).
- (BOOL)uvForScalar:(uint32_t)scalar uv:(WFHGlyphUV *)uv;

@end

NS_ASSUME_NONNULL_END
