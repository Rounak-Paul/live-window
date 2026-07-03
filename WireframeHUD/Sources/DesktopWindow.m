#import "DesktopWindow.h"

/// Content view whose hit test only admits the terminal view; everything
/// else is visually part of the wallpaper and must not swallow clicks.
@interface WFHContentView : NSView
@property (nonatomic, weak) TerminalView *terminalView;
@end

@implementation WFHContentView

- (NSView *)hitTest:(NSPoint)point {
    NSView *hit = [super hitTest:point];
    TerminalView *terminal = self.terminalView;
    if (hit && terminal && (hit == terminal || [hit isDescendantOf:terminal])) {
        return hit;
    }
    return nil;
}

@end

@interface DesktopWindow () <NSWindowDelegate>
@end

@implementation DesktopWindow {
    MTKView *_mtkView;
}

- (instancetype)initWithScreen:(NSScreen *)screen
                        device:(id<MTLDevice>)device
                         atlas:(GlyphAtlas *)atlas
                          mesh:(TerrainMesh *)mesh
                       session:(TerminalSession *)session {
    self = [super initWithContentRect:screen.frame
                            styleMask:NSWindowStyleMaskBorderless
                              backing:NSBackingStoreBuffered
                                defer:NO
                               screen:screen];
    if (!self) return nil;

    self.level = CGWindowLevelForKey(kCGDesktopIconWindowLevelKey) + 1;
    self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                              NSWindowCollectionBehaviorStationary |
                              NSWindowCollectionBehaviorIgnoresCycle;
    self.opaque = YES;
    self.backgroundColor = [NSColor blackColor];
    self.hasShadow = NO;
    self.releasedWhenClosed = NO;
    self.delegate = self;

    WFHContentView *content = [[WFHContentView alloc] initWithFrame:
        NSMakeRect(0, 0, screen.frame.size.width, screen.frame.size.height)];
    self.contentView = content;

    _mtkView = [[MTKView alloc] initWithFrame:content.bounds device:device];
    _mtkView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _mtkView.preferredFramesPerSecond = 30;
    _mtkView.clearColor = MTLClearColorMake(0, 0, 0, 1);
    [content addSubview:_mtkView];

    TerminalView *terminalView = nil;
    if (session) {
        terminalView = [[TerminalView alloc] initWithFrame:NSZeroRect];
        terminalView.session = session;
        [content addSubview:terminalView];
        content.terminalView = terminalView;
        _terminalView = terminalView;
    }

    _renderer = [[HUDRenderer alloc] initWithView:_mtkView
                                           device:device
                                            atlas:atlas
                                             mesh:mesh
                                          session:session
                                     terminalView:terminalView];
    _mtkView.delegate = _renderer;
    return self;
}

- (BOOL)canBecomeKeyWindow {
    return _terminalView != nil;
}

- (void)windowDidChangeOcclusionState:(NSNotification *)notification {
    _mtkView.paused = !(self.occlusionState & NSWindowOcclusionStateVisible);
}

@end
