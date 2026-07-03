#import "TextBuilder.h"

void WFHAppendGlyph(NSMutableData *data, GlyphAtlas *atlas, uint32_t scalar,
                    float penX, float baseline, float scaleFactor,
                    float gray, float alpha, float birth) {
    WFHGlyphUV uv;
    if (scalar <= 0x20 || ![atlas uvForScalar:scalar uv:&uv]) return;
    float pad = (float)atlas.cellPad * scaleFactor;
    float x0 = penX - pad;
    float y0 = baseline - ((float)atlas.ascent + (float)atlas.cellPad) * scaleFactor;
    float x1 = x0 + (float)atlas.cellWidth * scaleFactor;
    float y1 = y0 + (float)atlas.cellHeight * scaleFactor;
    WFHTextVertex v[6] = {
        {{x0, y0}, {uv.u0, uv.v0}, alpha, birth, gray, 0},
        {{x1, y0}, {uv.u1, uv.v0}, alpha, birth, gray, 0},
        {{x0, y1}, {uv.u0, uv.v1}, alpha, birth, gray, 0},
        {{x1, y0}, {uv.u1, uv.v0}, alpha, birth, gray, 0},
        {{x1, y1}, {uv.u1, uv.v1}, alpha, birth, gray, 0},
        {{x0, y1}, {uv.u0, uv.v1}, alpha, birth, gray, 0},
    };
    [data appendBytes:v length:sizeof(v)];
}

/// Extracts Unicode scalars from an NSString, composing surrogate pairs.
/// Returns the scalar count written into `out` (capacity must be >= length).
static NSUInteger scalarsFromString(NSString *string, uint32_t *out) {
    NSUInteger len = string.length;
    NSUInteger n = 0;
    for (NSUInteger i = 0; i < len; i++) {
        unichar c = [string characterAtIndex:i];
        if (CFStringIsSurrogateHighCharacter(c) && i + 1 < len) {
            unichar lo = [string characterAtIndex:i + 1];
            if (CFStringIsSurrogateLowCharacter(lo)) {
                out[n++] = CFStringGetLongCharacterForSurrogatePair(c, lo);
                i++;
                continue;
            }
        }
        out[n++] = c;
    }
    return n;
}

@implementation TextBuilder {
    GlyphAtlas *_atlas;
    NSMutableData *_data;
}

- (instancetype)initWithAtlas:(GlyphAtlas *)atlas {
    self = [super init];
    if (!self) return nil;
    _atlas = atlas;
    _data = [NSMutableData data];
    return self;
}

- (NSData *)vertexData {
    return _data;
}

- (NSUInteger)vertexCount {
    return _data.length / sizeof(WFHTextVertex);
}

- (void)reset {
    _data.length = 0;
}

- (float)widthOfString:(NSString *)string fontSizePx:(float)fontSizePx {
    uint32_t scalars[string.length + 1];
    NSUInteger n = scalarsFromString(string, scalars);
    float k = fontSizePx / (float)_atlas.fontPixelSize;
    return n * (float)_atlas.advance * k;
}

- (void)appendString:(NSString *)string
                   x:(float)x
            baseline:(float)baseline
          fontSizePx:(float)fontSizePx
                gray:(float)gray
               alpha:(float)alpha
               birth:(float)birth
               align:(WFHTextAlign)align {
    if (string.length == 0) return;
    uint32_t scalars[string.length + 1];
    NSUInteger n = scalarsFromString(string, scalars);
    float k = fontSizePx / (float)_atlas.fontPixelSize;
    float adv = (float)_atlas.advance * k;
    float width = n * adv;
    float pen = x;
    if (align == WFHTextAlignRight) pen -= width;
    else if (align == WFHTextAlignCenter) pen -= width * 0.5f;
    for (NSUInteger i = 0; i < n; i++) {
        WFHAppendGlyph(_data, _atlas, scalars[i], pen, baseline, k, gray, alpha, birth);
        pen += adv;
    }
}

@end
