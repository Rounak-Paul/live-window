#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "GlyphAtlas.h"

NS_ASSUME_NONNULL_BEGIN

/// Turns the current feed values into positioned text vertices: free-floating
/// telemetry readouts with no container boxes, grouped by proximity. Marks
/// itself dirty on any feed update and once per second for the clock; values
/// that changed since the last build get a `birth` stamp so the shader can
/// flash them briefly.
@interface HUDLayout : NSObject

@property (nonatomic, readonly) BOOL dirty;

- (instancetype)initWithAtlas:(GlyphAtlas *)atlas hasTerminal:(BOOL)hasTerminal;

/// Viewport in points, backing scale, and (if this screen hosts the terminal)
/// the terminal region in top-left-origin points. `shellName`/`gridInfo`
/// feed the terminal label and the corner build stamp.
- (void)setViewportWidth:(float)width
                  height:(float)height
                   scale:(float)scale
          terminalRegion:(CGRect)terminalRegion
               shellName:(nullable NSString *)shellName
                gridInfo:(NSString *)gridInfo;

/// Rebuilds the vertex data (WFHTextVertex array) and clears the dirty flag.
/// `now` is the renderer clock used for birth stamps.
- (NSData *)buildAtTime:(double)now;

- (void)invalidate;

@end

NS_ASSUME_NONNULL_END
