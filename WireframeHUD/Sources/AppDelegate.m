#import "AppDelegate.h"
#import <Metal/Metal.h>
#import "DesktopWindow.h"
#import "Feeds/FeedManager.h"
#import "Feeds/WFHJSON.h"

@implementation AppDelegate {
    id<MTLDevice> _device;
    GlyphAtlas *_atlas;
    TerrainMesh *_mesh;
    TerminalSession *_session;
    NSMutableArray<DesktopWindow *> *_windows;
    NSStatusItem *_statusItem;
    NSUInteger _screenChangeToken;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];

    _device = MTLCreateSystemDefaultDevice();
    if (!_device) {
        NSLog(@"[app] no Metal device available — cannot run");
        [NSApp terminate:nil];
        return;
    }

    _atlas = [[GlyphAtlas alloc] initWithDevice:_device];
    _mesh = [[TerrainMesh alloc] initWithDevice:_device];
    _session = [[TerminalSession alloc] init];
    _windows = [NSMutableArray array];

    [[FeedManager shared] start];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(feedUpdated:)
                                                 name:WFHFeedUpdatedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(screensChanged:)
                                                 name:NSApplicationDidChangeScreenParametersNotification
                                               object:nil];

    [self setupMainMenu];
    [self setupStatusItem];
    [self buildWindows];
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    [_session shutdown];
    [[FeedManager shared] stop];
}

#pragma mark - Windows

- (void)buildWindows {
    for (DesktopWindow *window in _windows) [window close];
    [_windows removeAllObjects];

    NSArray<NSScreen *> *screens = NSScreen.screens;
    for (NSUInteger i = 0; i < screens.count; i++) {
        TerminalSession *session = (i == 0) ? _session : nil;
        DesktopWindow *window = [[DesktopWindow alloc] initWithScreen:screens[i]
                                                               device:_device
                                                                atlas:_atlas
                                                                 mesh:_mesh
                                                              session:session];
        [window orderFrontRegardless];
        [window.renderer primeLayout];
        [_windows addObject:window];
    }
}

- (void)screensChanged:(NSNotification *)notification {
    // Display reconfiguration fires in bursts; rebuild once things settle.
    NSUInteger token = ++_screenChangeToken;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (token == self->_screenChangeToken) [self buildWindows];
    });
}

#pragma mark - Data -> mesh

- (void)feedUpdated:(NSNotification *)note {
    LiveFeed *feed = note.object;
    if (![feed.name isEqualToString:WFHFeedTelemetry]) return;
    NSDictionary *v = feed.value;
    double cpu = WFHNum(v[@"cpu"]);
    double net = WFHNum(v[@"rxBps"]) + WFHNum(v[@"txBps"]);
    if (isnan(cpu)) cpu = 0;
    if (isnan(net)) net = 0;
    float activity = (float)(0.10 + cpu * 0.80 + fmin(net / (25.0 * 1048576.0), 0.25));
    [_mesh pushSample:fminf(activity, 1.0f)];
}

#pragma mark - Menus

- (void)setupMainMenu {
    NSMenu *mainMenu = [[NSMenu alloc] init];

    NSMenuItem *appItem = [[NSMenuItem alloc] init];
    NSMenu *appMenu = [[NSMenu alloc] init];
    [appMenu addItemWithTitle:@"Quit WireframeHUD" action:@selector(terminate:) keyEquivalent:@"q"];
    appItem.submenu = appMenu;
    [mainMenu addItem:appItem];

    NSMenuItem *editItem = [[NSMenuItem alloc] init];
    NSMenu *editMenu = [[NSMenu alloc] initWithTitle:@"Edit"];
    [editMenu addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
    editItem.submenu = editMenu;
    [mainMenu addItem:editItem];

    NSApp.mainMenu = mainMenu;
}

- (void)setupStatusItem {
    _statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    _statusItem.button.image = [NSImage imageWithSystemSymbolName:@"waveform.path.ecg"
                                         accessibilityDescription:@"WireframeHUD"];

    NSMenu *menu = [[NSMenu alloc] init];
    [menu addItemWithTitle:@"Focus Terminal"
                    action:@selector(toggleTerminalFocus:)
             keyEquivalent:@"t"].target = self;
    [menu addItemWithTitle:@"Restart Shell"
                    action:@selector(restartShell:)
             keyEquivalent:@""].target = self;
    [menu addItemWithTitle:@"Refresh Feeds"
                    action:@selector(refreshFeeds:)
             keyEquivalent:@"r"].target = self;
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"Quit WireframeHUD"
                    action:@selector(terminate:)
             keyEquivalent:@"q"];
    _statusItem.menu = menu;
}

- (DesktopWindow *)terminalWindow {
    for (DesktopWindow *window in _windows) {
        if (window.terminalView) return window;
    }
    return nil;
}

- (void)toggleTerminalFocus:(id)sender {
    DesktopWindow *window = [self terminalWindow];
    if (!window) return;
    if (window.isKeyWindow && window.firstResponder == window.terminalView) {
        [NSApp deactivate];
        return;
    }
    [NSApp activateIgnoringOtherApps:YES];
    [window makeKeyWindow];
    [window makeFirstResponder:window.terminalView];
}

- (void)restartShell:(id)sender {
    if (_session.alive) [_session shutdown];
    [_session restart];
}

- (void)refreshFeeds:(id)sender {
    [[FeedManager shared] refreshAll];
}

@end
