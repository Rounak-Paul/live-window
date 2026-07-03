#import <Foundation/Foundation.h>
#import "GlyphAtlas.h"
#import "WFHShaderTypes.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, WFHTextAlign) {
    WFHTextAlignLeft,
    WFHTextAlignCenter,
    WFHTextAlignRight,
};

/// Accumulates WFHTextVertex quads for single-line monospace strings placed
/// at absolute pixel positions (top-left origin, y = baseline).
@interface TextBuilder : NSObject

@property (nonatomic, readonly) NSData *vertexData;
@property (nonatomic, readonly) NSUInteger vertexCount;

- (instancetype)initWithAtlas:(GlyphAtlas *)atlas;

/// Appends one line of text. `fontSizePx` is the rendered glyph size in
/// pixels; `birth` (renderer clock, 0 = never) drives the update flash.
- (void)appendString:(NSString *)string
                   x:(float)x
            baseline:(float)baseline
          fontSizePx:(float)fontSizePx
                gray:(float)gray
               alpha:(float)alpha
               birth:(float)birth
               align:(WFHTextAlign)align;

/// Monospace width in pixels of `string` at `fontSizePx`.
- (float)widthOfString:(NSString *)string fontSizePx:(float)fontSizePx;

- (void)reset;

@end

/// Appends one glyph quad directly to `data` (used by the terminal cell path,
/// which bypasses NSString handling). No-op for scalars missing from the atlas.
void WFHAppendGlyph(NSMutableData *data, GlyphAtlas *atlas, uint32_t scalar,
                    float penX, float baseline, float scaleFactor,
                    float gray, float alpha, float birth);

NS_ASSUME_NONNULL_END
