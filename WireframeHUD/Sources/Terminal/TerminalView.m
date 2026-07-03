#import "TerminalView.h"

@implementation TerminalView {
    NSString *_markedText;
}

- (BOOL)acceptsFirstResponder {
    return YES;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    return YES;
}

- (BOOL)focused {
    return self.window.isKeyWindow && self.window.firstResponder == self;
}

- (void)mouseDown:(NSEvent *)event {
    TerminalSession *session = self.session;
    if (session && !session.alive) {
        [session restart];
    }
    [NSApp activateIgnoringOtherApps:YES];
    [self.window makeKeyWindow];
    [self.window makeFirstResponder:self];
}

- (void)keyDown:(NSEvent *)event {
    TerminalSession *session = self.session;
    if (!session || !session.alive) return;

    NSEventModifierFlags flags = event.modifierFlags;
    if (flags & NSEventModifierFlagControl) {
        NSString *chars = event.charactersIgnoringModifiers.lowercaseString;
        if (chars.length == 1) {
            unichar c = [chars characterAtIndex:0];
            if (c < 0x80) {
                WFHTermMod mods = WFHTermModCtrl;
                if (flags & NSEventModifierFlagShift) mods |= WFHTermModShift;
                if (flags & NSEventModifierFlagOption) mods |= WFHTermModAlt;
                [session.bridge sendScalar:c modifiers:mods];
                return;
            }
        }
    }
    [self interpretKeyEvents:@[event]];
}

- (void)doCommandBySelector:(SEL)selector {
    VTermBridge *bridge = self.session.bridge;
    if (!bridge) return;
    if (selector == @selector(insertNewline:)) [bridge sendKey:WFHTermKeyEnter modifiers:WFHTermModNone];
    else if (selector == @selector(insertTab:)) [bridge sendKey:WFHTermKeyTab modifiers:WFHTermModNone];
    else if (selector == @selector(insertBacktab:)) [bridge sendKey:WFHTermKeyTab modifiers:WFHTermModShift];
    else if (selector == @selector(deleteBackward:)) [bridge sendKey:WFHTermKeyBackspace modifiers:WFHTermModNone];
    else if (selector == @selector(deleteForward:)) [bridge sendKey:WFHTermKeyDelete modifiers:WFHTermModNone];
    else if (selector == @selector(cancelOperation:)) [bridge sendKey:WFHTermKeyEscape modifiers:WFHTermModNone];
    else if (selector == @selector(moveUp:)) [bridge sendKey:WFHTermKeyUp modifiers:WFHTermModNone];
    else if (selector == @selector(moveDown:)) [bridge sendKey:WFHTermKeyDown modifiers:WFHTermModNone];
    else if (selector == @selector(moveLeft:)) [bridge sendKey:WFHTermKeyLeft modifiers:WFHTermModNone];
    else if (selector == @selector(moveRight:)) [bridge sendKey:WFHTermKeyRight modifiers:WFHTermModNone];
    else if (selector == @selector(moveToBeginningOfLine:)) [bridge sendKey:WFHTermKeyHome modifiers:WFHTermModNone];
    else if (selector == @selector(moveToEndOfLine:)) [bridge sendKey:WFHTermKeyEnd modifiers:WFHTermModNone];
    else if (selector == @selector(scrollPageUp:)) [bridge sendKey:WFHTermKeyPageUp modifiers:WFHTermModNone];
    else if (selector == @selector(scrollPageDown:)) [bridge sendKey:WFHTermKeyPageDown modifiers:WFHTermModNone];
    // Unhandled selectors are dropped silently; a terminal has no use for them.
}

- (void)paste:(id)sender {
    NSString *text = [[NSPasteboard generalPasteboard] stringForType:NSPasteboardTypeString];
    if (text.length) [self.session.bridge sendPasteText:text];
}

#pragma mark - NSTextInputClient

- (void)insertText:(id)string replacementRange:(NSRange)replacementRange {
    NSString *text = [string isKindOfClass:[NSAttributedString class]]
        ? [string string] : string;
    if (![text isKindOfClass:[NSString class]] || text.length == 0) return;
    _markedText = nil;
    VTermBridge *bridge = self.session.bridge;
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
        [bridge sendScalar:scalar modifiers:WFHTermModNone];
    }
}

- (void)setMarkedText:(id)string
        selectedRange:(NSRange)selectedRange
     replacementRange:(NSRange)replacementRange {
    NSString *text = [string isKindOfClass:[NSAttributedString class]]
        ? [string string] : string;
    _markedText = [text isKindOfClass:[NSString class]] && text.length ? text : nil;
}

- (void)unmarkText {
    _markedText = nil;
}

- (BOOL)hasMarkedText {
    return _markedText != nil;
}

- (NSRange)markedRange {
    return _markedText ? NSMakeRange(0, _markedText.length) : NSMakeRange(NSNotFound, 0);
}

- (NSRange)selectedRange {
    return NSMakeRange(NSNotFound, 0);
}

- (nullable NSAttributedString *)attributedSubstringForProposedRange:(NSRange)range
                                                         actualRange:(NSRangePointer)actualRange {
    return nil;
}

- (NSArray<NSAttributedStringKey> *)validAttributesForMarkedText {
    return @[];
}

- (NSRect)firstRectForCharacterRange:(NSRange)range actualRange:(NSRangePointer)actualRange {
    NSRect rect = [self convertRect:self.bounds toView:nil];
    return [self.window convertRectToScreen:rect];
}

- (NSUInteger)characterIndexForPoint:(NSPoint)point {
    return 0;
}

@end
