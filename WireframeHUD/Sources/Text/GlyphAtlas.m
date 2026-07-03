#import "GlyphAtlas.h"
#import <CoreText/CoreText.h>

static const CGFloat kFontPixelSize = 48.0;
static const CGFloat kCellPad = 10.0;
static const NSUInteger kAtlasCols = 16;

@implementation GlyphAtlas {
    NSDictionary<NSNumber *, NSNumber *> *_indexForScalar;
    NSData *_uvTable;
}

- (instancetype)initWithDevice:(id<MTLDevice>)device {
    self = [super init];
    if (!self) return nil;
    _fontPixelSize = kFontPixelSize;
    _cellPad = kCellPad;

    CTFontRef primary = (__bridge_retained CTFontRef)
        [NSFont monospacedSystemFontOfSize:kFontPixelSize weight:NSFontWeightRegular];
    CTFontRef fallback = CTFontCreateWithName(CFSTR("Menlo"), kFontPixelSize, NULL);

    _ascent = CTFontGetAscent(primary);
    _descent = CTFontGetDescent(primary);
    _lineHeight = _ascent + _descent + CTFontGetLeading(primary);

    UniChar em = 'M';
    CGGlyph emGlyph = 0;
    CTFontGetGlyphsForCharacters(primary, &em, &emGlyph, 1);
    _advance = CTFontGetAdvancesForGlyphs(primary, kCTFontOrientationHorizontal,
                                          &emGlyph, NULL, 1);

    _cellWidth = ceil(_advance) + 2.0 * kCellPad;
    _cellHeight = ceil(_ascent + _descent) + 2.0 * kCellPad;

    NSArray<NSValue *> *ranges = @[
        [NSValue valueWithRange:NSMakeRange(0x0020, 0x005F)],  // ASCII
        [NSValue valueWithRange:NSMakeRange(0x00B0, 0x0001)],  // °
        [NSValue valueWithRange:NSMakeRange(0x00B7, 0x0001)],  // ·
        [NSValue valueWithRange:NSMakeRange(0x00D7, 0x0001)],  // ×
        [NSValue valueWithRange:NSMakeRange(0x2013, 0x0002)],  // – —
        [NSValue valueWithRange:NSMakeRange(0x2022, 0x0001)],  // •
        [NSValue valueWithRange:NSMakeRange(0x2026, 0x0001)],  // …
        [NSValue valueWithRange:NSMakeRange(0x2190, 0x0004)],  // arrows
        [NSValue valueWithRange:NSMakeRange(0x2500, 0x0080)],  // box drawing
        [NSValue valueWithRange:NSMakeRange(0x2580, 0x0014)],  // blocks
        [NSValue valueWithRange:NSMakeRange(0x25A0, 0x0002)],  // ■ □
        [NSValue valueWithRange:NSMakeRange(0x25B2, 0x0001)],  // ▲
        [NSValue valueWithRange:NSMakeRange(0x25BC, 0x0001)],  // ▼
        [NSValue valueWithRange:NSMakeRange(0x25CB, 0x0001)],  // ○
        [NSValue valueWithRange:NSMakeRange(0x25CF, 0x0001)],  // ●
    ];
    NSMutableArray<NSNumber *> *scalars = [NSMutableArray array];
    for (NSValue *v in ranges) {
        NSRange r = v.rangeValue;
        for (NSUInteger s = r.location; s < NSMaxRange(r); s++) {
            [scalars addObject:@(s)];
        }
    }

    NSUInteger count = scalars.count;
    NSUInteger atlasRows = (count + kAtlasCols - 1) / kAtlasCols;
    NSUInteger texW = kAtlasCols * (NSUInteger)_cellWidth;
    NSUInteger texH = atlasRows * (NSUInteger)_cellHeight;

    CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray();
    CGContextRef ctx = CGBitmapContextCreate(NULL, texW, texH, 8, texW, gray,
                                             (CGBitmapInfo)kCGImageAlphaNone);
    CGColorSpaceRelease(gray);
    CGContextSetGrayFillColor(ctx, 1.0, 1.0);
    CGContextSetAllowsAntialiasing(ctx, true);
    CGContextSetShouldSmoothFonts(ctx, false);

    NSMutableDictionary<NSNumber *, NSNumber *> *map = [NSMutableDictionary dictionary];
    NSMutableData *uvData = [NSMutableData dataWithLength:count * sizeof(WFHGlyphUV)];
    WFHGlyphUV *uvs = uvData.mutableBytes;

    NSUInteger placed = 0;
    for (NSNumber *num in scalars) {
        UniChar ch = (UniChar)num.unsignedIntegerValue;
        CGGlyph glyph = 0;
        CTFontRef font = primary;
        if (!CTFontGetGlyphsForCharacters(primary, &ch, &glyph, 1) || glyph == 0) {
            font = fallback;
            if (!CTFontGetGlyphsForCharacters(fallback, &ch, &glyph, 1) || glyph == 0) {
                continue;
            }
        }
        NSUInteger col = placed % kAtlasCols;
        NSUInteger row = placed / kAtlasCols;
        CGFloat cellX = col * _cellWidth;
        CGFloat cellTop = row * _cellHeight;
        CGPoint pos = CGPointMake(cellX + kCellPad,
                                  (CGFloat)texH - cellTop - kCellPad - _ascent);
        CTFontDrawGlyphs(font, &glyph, &pos, 1, ctx);

        uvs[placed] = (WFHGlyphUV){
            (float)(cellX / texW),
            (float)(cellTop / texH),
            (float)((cellX + _cellWidth) / texW),
            (float)((cellTop + _cellHeight) / texH),
        };
        map[num] = @(placed);
        placed++;
    }

    MTLTextureDescriptor *desc =
        [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR8Unorm
                                                           width:texW
                                                          height:texH
                                                       mipmapped:NO];
    desc.usage = MTLTextureUsageShaderRead;
    _texture = [device newTextureWithDescriptor:desc];
    [_texture replaceRegion:MTLRegionMake2D(0, 0, texW, texH)
                mipmapLevel:0
                  withBytes:CGBitmapContextGetData(ctx)
                bytesPerRow:texW];

    CGContextRelease(ctx);
    CFRelease(primary);
    CFRelease(fallback);

    _indexForScalar = map;
    _uvTable = uvData;
    return self;
}

- (BOOL)uvForScalar:(uint32_t)scalar uv:(WFHGlyphUV *)uv {
    NSNumber *idx = _indexForScalar[@(scalar)];
    if (!idx) return NO;
    const WFHGlyphUV *table = _uvTable.bytes;
    *uv = table[idx.unsignedIntegerValue];
    return YES;
}

@end
