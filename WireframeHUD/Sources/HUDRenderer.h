#import <Cocoa/Cocoa.h>
#import <MetalKit/MetalKit.h>
#import "TerrainMesh.h"
#import "GlyphAtlas.h"
#import "TerminalSession.h"
#import "TerminalView.h"

NS_ASSUME_NONNULL_BEGIN

/// MTKView delegate that composes the whole wallpaper each frame:
/// starfield particles, the live wireframe terrain, floating telemetry text,
/// and (on the primary screen) the terminal cell grid — rendered into an
/// offscreen target and composited with a threshold+blur bloom pass.
/// Runs at 30fps; bloom intensity pulses briefly on feed refreshes instead of
/// animating continuously.
@interface HUDRenderer : NSObject <MTKViewDelegate>

/// `session`/`terminalView` are nil on screens without the terminal.
- (instancetype)initWithView:(MTKView *)view
                      device:(id<MTLDevice>)device
                       atlas:(GlyphAtlas *)atlas
                        mesh:(TerrainMesh *)mesh
                     session:(nullable TerminalSession *)session
                terminalView:(nullable TerminalView *)terminalView;

/// Runs the size-dependent layout (offscreen textures, HUD positions,
/// terminal region + PTY size) against the view's current drawable size.
/// Call once after the window is on screen.
- (void)primeLayout;

@end

NS_ASSUME_NONNULL_END
