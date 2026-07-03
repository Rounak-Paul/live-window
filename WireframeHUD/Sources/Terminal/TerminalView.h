#import <Cocoa/Cocoa.h>
#import "TerminalSession.h"

NS_ASSUME_NONNULL_BEGIN

/// Transparent input surface for the embedded terminal. Draws nothing itself
/// (the Metal HUD renders the cell grid); it exists to receive clicks and
/// keyboard/IME input inside the terminal region and route them to the
/// TerminalSession. Clicking it activates the app and takes key focus;
/// clicking a dead terminal restarts the shell.
@interface TerminalView : NSView <NSTextInputClient>

@property (nonatomic, weak) TerminalSession *session;

/// YES when this view is first responder in the key window — the renderer
/// uses it for the cursor/hairline focus styling.
@property (nonatomic, readonly) BOOL focused;

@end

NS_ASSUME_NONNULL_END
