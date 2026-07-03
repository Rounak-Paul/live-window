#import <Foundation/Foundation.h>
#import "VTermBridge.h"

NS_ASSUME_NONNULL_BEGIN

/// Posted on the main thread when the shell dies or is restarted.
extern NSNotificationName const WFHTerminalStateChangedNotification;

/// Couples one PTYSession to one VTermBridge and survives window rebuilds
/// (display reconfiguration), so the running shell is never lost with its
/// window. Main-thread only.
@interface TerminalSession : NSObject

@property (nonatomic, readonly) VTermBridge *bridge;
@property (nonatomic, readonly) BOOL alive;
@property (nonatomic, readonly) NSString *shellName;

/// Starts the shell immediately at a default 80x24; call resizeRows:cols:
/// once the on-screen terminal region is known.
- (instancetype)init;

/// Respawns the shell after it has exited. No-op while alive.
- (void)restart;

- (void)resizeRows:(int)rows cols:(int)cols;

/// Terminates the shell for app shutdown.
- (void)shutdown;

@end

NS_ASSUME_NONNULL_END
