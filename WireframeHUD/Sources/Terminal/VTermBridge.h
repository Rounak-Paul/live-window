#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// One terminal screen cell, pre-mapped to the HUD's monochrome palette.
/// `ch` is 0 for empty cells and wide-glyph continuations.
typedef struct {
    uint32_t ch;
    float fgGray;
    float bgGray;   // 0 means "no background quad"
    uint8_t width;
} WFHTermCell;

typedef NS_ENUM(NSInteger, WFHTermKey) {
    WFHTermKeyEnter,
    WFHTermKeyTab,
    WFHTermKeyBackspace,
    WFHTermKeyEscape,
    WFHTermKeyUp,
    WFHTermKeyDown,
    WFHTermKeyLeft,
    WFHTermKeyRight,
    WFHTermKeyHome,
    WFHTermKeyEnd,
    WFHTermKeyPageUp,
    WFHTermKeyPageDown,
    WFHTermKeyDelete,
};

typedef NS_OPTIONS(NSInteger, WFHTermMod) {
    WFHTermModNone = 0,
    WFHTermModShift = 1 << 0,
    WFHTermModAlt = 1 << 1,
    WFHTermModCtrl = 1 << 2,
};

/// Wraps libvterm: maintains the screen-cell model for PTY output and turns
/// keyboard input into the byte sequences the shell expects (honoring
/// application cursor mode etc.). Main-thread only; vterm is not thread-safe.
@interface VTermBridge : NSObject

/// Bytes vterm wants sent back to the PTY (key encodings, query replies).
@property (nonatomic, copy, nullable) void (^outputHandler)(NSData *data);

@property (nonatomic, readonly) int rows;
@property (nonatomic, readonly) int cols;
@property (nonatomic, readonly) BOOL dirty;
@property (nonatomic, readonly) int cursorRow;
@property (nonatomic, readonly) int cursorCol;
@property (nonatomic, readonly) BOOL cursorVisible;

- (instancetype)initWithRows:(int)rows cols:(int)cols;

/// Feeds raw shell output into the terminal model.
- (void)feedData:(NSData *)data;

- (void)resizeRows:(int)rows cols:(int)cols;

/// Clears the screen model (used when respawning the shell).
- (void)resetScreen;

- (void)sendScalar:(uint32_t)scalar modifiers:(WFHTermMod)mods;
- (void)sendKey:(WFHTermKey)key modifiers:(WFHTermMod)mods;
- (void)sendPasteText:(NSString *)text;

/// Row-major cell grid (rows * cols entries), refreshed from vterm if dirty.
/// Clears the dirty flag. The pointer stays valid until the next resize.
- (const WFHTermCell *)snapshot;

@end

NS_ASSUME_NONNULL_END
