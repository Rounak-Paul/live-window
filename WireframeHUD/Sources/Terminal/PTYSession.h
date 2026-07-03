#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Owns one forkpty()'d login shell. Output is read on a private queue and
/// delivered on the main thread; writes are serialized off the main thread.
@interface PTYSession : NSObject

/// Raw shell output, delivered on the main thread.
@property (nonatomic, copy, nullable) void (^dataHandler)(NSData *data);

/// Fired once on the main thread when the shell exits or the PTY errors out.
@property (nonatomic, copy, nullable) void (^exitHandler)(void);

@property (nonatomic, readonly) BOOL running;

/// Forks the user's $SHELL (fallback /bin/zsh) as a login shell on a fresh
/// PTY sized rows x cols. Returns NO if forkpty fails.
- (BOOL)startWithRows:(int)rows cols:(int)cols;

/// Queues `data` for writing to the shell's stdin.
- (void)writeData:(NSData *)data;

/// Propagates a new terminal size to the PTY (SIGWINCH to the shell).
- (void)resizeRows:(int)rows cols:(int)cols;

/// Hangs up the shell and releases the PTY.
- (void)terminate;

@end

NS_ASSUME_NONNULL_END
