#import <Cocoa/Cocoa.h>
#import <MetalKit/MetalKit.h>
#import "HUDRenderer.h"
#import "TerrainMesh.h"
#import "GlyphAtlas.h"
#import "TerminalSession.h"
#import "TerminalView.h"

NS_ASSUME_NONNULL_BEGIN

/// Borderless full-screen window pinned one level above the desktop icons,
/// present on every Space and ignored by window cycling. The content view's
/// hit test lets only the terminal region receive mouse events; the rest of
/// the wallpaper is pure decoration. Pauses rendering while fully occluded
/// (e.g. under a full-screen app) to save power.
@interface DesktopWindow : NSWindow

@property (nonatomic, readonly) HUDRenderer *renderer;
@property (nonatomic, readonly, nullable) TerminalView *terminalView;

/// `session` non-nil makes this the interactive screen hosting the terminal.
- (instancetype)initWithScreen:(NSScreen *)screen
                        device:(id<MTLDevice>)device
                         atlas:(GlyphAtlas *)atlas
                          mesh:(TerrainMesh *)mesh
                       session:(nullable TerminalSession *)session;

@end

NS_ASSUME_NONNULL_END
