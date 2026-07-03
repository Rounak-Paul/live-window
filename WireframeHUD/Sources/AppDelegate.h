#import <Cocoa/Cocoa.h>

/// Wires the app together: Metal device, shared glyph atlas and terrain mesh,
/// feed startup, one DesktopWindow per screen (terminal on the primary), the
/// menu-bar status item, and display-reconfiguration handling.
@interface AppDelegate : NSObject <NSApplicationDelegate>
@end
