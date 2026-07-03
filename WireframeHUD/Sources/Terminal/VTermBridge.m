#import "VTermBridge.h"
#include <vterm.h>

/// Maps a vterm RGB color to the HUD's monochrome ramp. Foreground colors are
/// lifted so ANSI-colored output stays legible on black; backgrounds keep
/// their raw luminance so default black produces no quad.
static float fgGrayFromColor(const VTermColor *c) {
    float lum = (0.299f * c->rgb.red + 0.587f * c->rgb.green + 0.114f * c->rgb.blue) / 255.0f;
    return 0.42f + 0.58f * lum;
}

static float bgGrayFromColor(const VTermColor *c) {
    float lum = (0.299f * c->rgb.red + 0.587f * c->rgb.green + 0.114f * c->rgb.blue) / 255.0f;
    return lum < 0.03f ? 0.0f : 0.10f + 0.75f * lum;
}

@interface VTermBridge () {
@public
    VTerm *_vt;
    VTermScreen *_screen;
    WFHTermCell *_cells;
    BOOL _dirty;
}
- (void)setCursorRow:(int)row col:(int)col visible:(BOOL)visible;
- (void)setCursorVisibleProp:(BOOL)visible;
@end

static void outputCallback(const char *s, size_t len, void *user) {
    VTermBridge *bridge = (__bridge VTermBridge *)user;
    if (bridge.outputHandler && len > 0) {
        bridge.outputHandler([NSData dataWithBytes:s length:len]);
    }
}

static int damageCallback(VTermRect rect, void *user) {
    VTermBridge *bridge = (__bridge VTermBridge *)user;
    bridge->_dirty = YES;
    return 1;
}

static int moveCursorCallback(VTermPos pos, VTermPos oldpos, int visible, void *user) {
    VTermBridge *bridge = (__bridge VTermBridge *)user;
    [bridge setCursorRow:pos.row col:pos.col visible:visible != 0];
    return 1;
}

static int setTermPropCallback(VTermProp prop, VTermValue *val, void *user) {
    if (prop == VTERM_PROP_CURSORVISIBLE) {
        VTermBridge *bridge = (__bridge VTermBridge *)user;
        [bridge setCursorVisibleProp:val->boolean != 0];
    }
    return 1;
}

static int bellCallback(void *user) {
    return 1;
}

static int resizeCallback(int rows, int cols, void *user) {
    VTermBridge *bridge = (__bridge VTermBridge *)user;
    bridge->_dirty = YES;
    return 1;
}

static const VTermScreenCallbacks kScreenCallbacks = {
    .damage = damageCallback,
    .movecursor = moveCursorCallback,
    .settermprop = setTermPropCallback,
    .bell = bellCallback,
    .resize = resizeCallback,
};

@implementation VTermBridge

- (instancetype)initWithRows:(int)rows cols:(int)cols {
    self = [super init];
    if (!self) return nil;
    _rows = rows;
    _cols = cols;
    _cursorVisible = YES;
    _vt = vterm_new(rows, cols);
    vterm_set_utf8(_vt, 1);
    vterm_output_set_callback(_vt, outputCallback, (__bridge void *)self);

    VTermColor fg, bg;
    vterm_color_rgb(&fg, 235, 235, 235);
    vterm_color_rgb(&bg, 0, 0, 0);
    vterm_state_set_default_colors(vterm_obtain_state(_vt), &fg, &bg);

    _screen = vterm_obtain_screen(_vt);
    vterm_screen_set_callbacks(_screen, &kScreenCallbacks, (__bridge void *)self);
    vterm_screen_set_damage_merge(_screen, VTERM_DAMAGE_SCROLL);
    vterm_screen_enable_altscreen(_screen, 1);
    vterm_screen_reset(_screen, 1);

    _cells = calloc((size_t)rows * (size_t)cols, sizeof(WFHTermCell));
    _dirty = YES;
    return self;
}

- (void)dealloc {
    free(_cells);
    vterm_free(_vt);
}

- (void)setCursorRow:(int)row col:(int)col visible:(BOOL)visible {
    _cursorRow = row;
    _cursorCol = col;
    _cursorVisible = visible;
    _dirty = YES;
}

- (void)setCursorVisibleProp:(BOOL)visible {
    _cursorVisible = visible;
    _dirty = YES;
}

- (BOOL)dirty {
    return _dirty;
}

- (void)feedData:(NSData *)data {
    vterm_input_write(_vt, data.bytes, data.length);
}

- (void)resizeRows:(int)rows cols:(int)cols {
    if (rows == _rows && cols == _cols) return;
    _rows = rows;
    _cols = cols;
    free(_cells);
    _cells = calloc((size_t)rows * (size_t)cols, sizeof(WFHTermCell));
    vterm_set_size(_vt, rows, cols);
    _dirty = YES;
}

- (void)resetScreen {
    vterm_screen_reset(_screen, 1);
    _dirty = YES;
}

static VTermModifier vtermMods(WFHTermMod mods) {
    VTermModifier m = VTERM_MOD_NONE;
    if (mods & WFHTermModShift) m |= VTERM_MOD_SHIFT;
    if (mods & WFHTermModAlt) m |= VTERM_MOD_ALT;
    if (mods & WFHTermModCtrl) m |= VTERM_MOD_CTRL;
    return m;
}

- (void)sendScalar:(uint32_t)scalar modifiers:(WFHTermMod)mods {
    vterm_keyboard_unichar(_vt, scalar, vtermMods(mods));
}

- (void)sendKey:(WFHTermKey)key modifiers:(WFHTermMod)mods {
    static const VTermKey map[] = {
        [WFHTermKeyEnter] = VTERM_KEY_ENTER,
        [WFHTermKeyTab] = VTERM_KEY_TAB,
        [WFHTermKeyBackspace] = VTERM_KEY_BACKSPACE,
        [WFHTermKeyEscape] = VTERM_KEY_ESCAPE,
        [WFHTermKeyUp] = VTERM_KEY_UP,
        [WFHTermKeyDown] = VTERM_KEY_DOWN,
        [WFHTermKeyLeft] = VTERM_KEY_LEFT,
        [WFHTermKeyRight] = VTERM_KEY_RIGHT,
        [WFHTermKeyHome] = VTERM_KEY_HOME,
        [WFHTermKeyEnd] = VTERM_KEY_END,
        [WFHTermKeyPageUp] = VTERM_KEY_PAGEUP,
        [WFHTermKeyPageDown] = VTERM_KEY_PAGEDOWN,
        [WFHTermKeyDelete] = VTERM_KEY_DEL,
    };
    if (key < 0 || (NSUInteger)key >= sizeof(map) / sizeof(map[0])) return;
    vterm_keyboard_key(_vt, map[key], vtermMods(mods));
}

- (void)sendPasteText:(NSString *)text {
    if (text.length == 0) return;
    vterm_keyboard_start_paste(_vt);
    NSUInteger len = text.length;
    for (NSUInteger i = 0; i < len; i++) {
        unichar c = [text characterAtIndex:i];
        uint32_t scalar = c;
        if (CFStringIsSurrogateHighCharacter(c) && i + 1 < len) {
            unichar lo = [text characterAtIndex:i + 1];
            if (CFStringIsSurrogateLowCharacter(lo)) {
                scalar = CFStringGetLongCharacterForSurrogatePair(c, lo);
                i++;
            }
        }
        if (scalar == '\n') scalar = '\r';
        vterm_keyboard_unichar(_vt, scalar, VTERM_MOD_NONE);
    }
    vterm_keyboard_end_paste(_vt);
}

- (const WFHTermCell *)snapshot {
    if (!_dirty) return _cells;
    for (int r = 0; r < _rows; r++) {
        for (int c = 0; c < _cols; c++) {
            VTermScreenCell cell;
            VTermPos pos = {.row = r, .col = c};
            WFHTermCell *out = &_cells[r * _cols + c];
            if (!vterm_screen_get_cell(_screen, pos, &cell)) {
                *out = (WFHTermCell){0, 0, 0, 1};
                continue;
            }
            uint32_t ch = cell.chars[0];
            if (ch == (uint32_t)-1) ch = 0;  // wide-glyph continuation

            VTermColor fg = cell.fg, bg = cell.bg;
            vterm_screen_convert_color_to_rgb(_screen, &fg);
            vterm_screen_convert_color_to_rgb(_screen, &bg);
            float fgGray = fgGrayFromColor(&fg);
            float bgGray = bgGrayFromColor(&bg);
            if (cell.attrs.bold) fgGray = fminf(fgGray + 0.12f, 1.0f);
            if (cell.attrs.reverse) {
                float swap = fgGray;
                fgGray = fminf(bgGray, 0.15f);
                bgGray = fmaxf(swap, 0.55f);
            }
            *out = (WFHTermCell){
                .ch = ch,
                .fgGray = fgGray,
                .bgGray = bgGray,
                .width = (uint8_t)(cell.width > 0 ? cell.width : 1),
            };
        }
    }
    _dirty = NO;
    return _cells;
}

@end
