#import "TerminalSession.h"
#import "PTYSession.h"

NSNotificationName const WFHTerminalStateChangedNotification =
    @"WFHTerminalStateChangedNotification";

@implementation TerminalSession {
    PTYSession *_pty;
    int _rows, _cols;
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    _rows = 24;
    _cols = 80;
    const char *shell = getenv("SHELL");
    NSString *path = shell && shell[0] ? @(shell) : @"/bin/zsh";
    _shellName = path.lastPathComponent;
    _bridge = [[VTermBridge alloc] initWithRows:_rows cols:_cols];

    __weak TerminalSession *weakSelf = self;
    _bridge.outputHandler = ^(NSData *data) {
        [weakSelf writeToShell:data];
    };
    [self spawn];
    return self;
}

- (void)writeToShell:(NSData *)data {
    [_pty writeData:data];
}

- (void)spawn {
    PTYSession *pty = [[PTYSession alloc] init];
    __weak TerminalSession *weakSelf = self;
    pty.dataHandler = ^(NSData *data) {
        [weakSelf.bridge feedData:data];
    };
    pty.exitHandler = ^{
        [weakSelf shellExited];
    };
    if (![pty startWithRows:_rows cols:_cols]) {
        _alive = NO;
        return;
    }
    _pty = pty;
    _alive = YES;
}

- (void)shellExited {
    _alive = NO;
    _pty = nil;
    [[NSNotificationCenter defaultCenter]
        postNotificationName:WFHTerminalStateChangedNotification object:self];
}

- (void)restart {
    if (_alive) return;
    [_bridge resetScreen];
    [self spawn];
    [[NSNotificationCenter defaultCenter]
        postNotificationName:WFHTerminalStateChangedNotification object:self];
}

- (void)resizeRows:(int)rows cols:(int)cols {
    if (rows < 2 || cols < 10) return;
    if (rows == _rows && cols == _cols) return;
    _rows = rows;
    _cols = cols;
    [_bridge resizeRows:rows cols:cols];
    [_pty resizeRows:rows cols:cols];
}

- (void)shutdown {
    _pty.exitHandler = nil;
    [_pty terminate];
    _pty = nil;
    _alive = NO;
}

@end
