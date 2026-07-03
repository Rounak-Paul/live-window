#import "PTYSession.h"
#include <util.h>
#include <unistd.h>
#include <errno.h>
#include <sys/ioctl.h>
#include <signal.h>
#include <sys/wait.h>
#include <stdlib.h>
#include <string.h>

@implementation PTYSession {
    int _fd;
    pid_t _pid;
    dispatch_queue_t _ioQueue;
    dispatch_source_t _readSource;
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    _fd = -1;
    _pid = -1;
    _ioQueue = dispatch_queue_create("com.duke.wireframehud.pty", DISPATCH_QUEUE_SERIAL);
    return self;
}

- (BOOL)startWithRows:(int)rows cols:(int)cols {
    if (_running) return YES;
    struct winsize ws = {
        .ws_row = (unsigned short)rows,
        .ws_col = (unsigned short)cols,
    };
    int fd = -1;
    pid_t pid = forkpty(&fd, NULL, NULL, &ws);
    if (pid < 0) {
        NSLog(@"[pty] forkpty failed: %s", strerror(errno));
        return NO;
    }
    if (pid == 0) {
        setenv("TERM", "xterm-256color", 1);
        if (!getenv("LANG")) setenv("LANG", "en_US.UTF-8", 1);
        const char *shell = getenv("SHELL");
        if (!shell || !shell[0]) shell = "/bin/zsh";
        const char *base = strrchr(shell, '/');
        base = base ? base + 1 : shell;
        char arg0[64];
        snprintf(arg0, sizeof(arg0), "-%s", base);
        execl(shell, arg0, (char *)NULL);
        _exit(127);
    }
    _fd = fd;
    _pid = pid;
    _running = YES;

    _readSource = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ,
                                         (uintptr_t)fd, 0, _ioQueue);
    __weak PTYSession *weakSelf = self;
    dispatch_source_set_event_handler(_readSource, ^{
        [weakSelf drainReadableWithFD:fd];
    });
    dispatch_source_set_cancel_handler(_readSource, ^{
        close(fd);
    });
    dispatch_resume(_readSource);
    return YES;
}

- (void)drainReadableWithFD:(int)fd {
    uint8_t buf[32768];
    ssize_t n = read(fd, buf, sizeof(buf));
    if (n > 0) {
        NSData *data = [NSData dataWithBytes:buf length:(NSUInteger)n];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.dataHandler) self.dataHandler(data);
        });
        return;
    }
    if (n < 0 && (errno == EAGAIN || errno == EINTR)) return;
    [self handleShellExit];
}

- (void)handleShellExit {
    if (!_running) return;
    _running = NO;
    if (_readSource) {
        dispatch_source_cancel(_readSource);
        _readSource = nil;
    }
    _fd = -1;
    if (_pid > 0) {
        waitpid(_pid, NULL, WNOHANG);
        _pid = -1;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.exitHandler) self.exitHandler();
    });
}

- (void)writeData:(NSData *)data {
    if (!_running || data.length == 0) return;
    int fd = _fd;
    dispatch_async(_ioQueue, ^{
        const uint8_t *bytes = data.bytes;
        NSUInteger remaining = data.length;
        while (remaining > 0) {
            ssize_t n = write(fd, bytes, remaining);
            if (n > 0) {
                bytes += n;
                remaining -= (NSUInteger)n;
            } else if (n < 0 && errno == EINTR) {
                continue;
            } else {
                break;
            }
        }
    });
}

- (void)resizeRows:(int)rows cols:(int)cols {
    if (!_running) return;
    struct winsize ws = {
        .ws_row = (unsigned short)rows,
        .ws_col = (unsigned short)cols,
    };
    ioctl(_fd, TIOCSWINSZ, &ws);
}

- (void)terminate {
    if (!_running) return;
    pid_t pid = _pid;
    _running = NO;
    if (_readSource) {
        dispatch_source_cancel(_readSource);
        _readSource = nil;
    }
    _fd = -1;
    _pid = -1;
    if (pid > 0) {
        kill(pid, SIGHUP);
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            int status;
            if (waitpid(pid, &status, WNOHANG) == 0) {
                usleep(300000);
                if (waitpid(pid, &status, WNOHANG) == 0) {
                    kill(pid, SIGKILL);
                    waitpid(pid, &status, 0);
                }
            }
        });
    }
}

@end
