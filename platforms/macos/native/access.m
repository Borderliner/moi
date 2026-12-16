#import <AppKit/AppKit.h>
#include "accessibility/access.h"

// AppKit callbacks only queue SDL events. Nodes outliving a snapshot are
// detached so a stale assistive action cannot activate a different item.
@interface MoiElement : NSAccessibilityElement
@property int itemID, kind, flags;
@property float low, high, current;
@property SDL_Rect bounds;
@property (weak) NSView *host;
@end

@implementation MoiElement
- (BOOL)isAccessibilityEnabled { return self.itemID && (self.flags & MOI_ENABLED); }
- (BOOL)isAccessibilityFocused { return (self.flags & MOI_FOCUSED) != 0; }
- (BOOL)isAccessibilitySelected { return (self.flags & MOI_SELECTED) != 0; }
- (void)setAccessibilityFocused:(BOOL)focused {
    if (focused && self.isAccessibilityEnabled) moi_access_action(self.itemID, false);
}
- (NSRect)accessibilityFrame {
    NSView *view = self.host;
    SDL_Rect b = self.bounds;
    CGFloat y = view.isFlipped ? b.y : NSHeight(view.bounds) - b.y - b.h;
    NSRect rect = [view convertRect:NSMakeRect(b.x, y, b.w, b.h) toView:nil];
    return [view.window convertRectToScreen:rect];
}
- (BOOL)accessibilityPerformPress {
    if (!self.isAccessibilityEnabled || self.kind == MOI_LABEL || self.kind == MOI_PROGRESS) return NO;
    return moi_access_action(self.itemID, self.kind != MOI_FIELD);
}
- (BOOL)adjust:(int)direction {
    if (!self.isAccessibilityEnabled || self.kind != MOI_SLIDER) return NO;
    float value = self.current + direction * (self.high - self.low) / 20;
    return moi_access_progress(self.itemID, SDL_clamp(value, self.low, self.high));
}
- (BOOL)accessibilityPerformIncrement { return [self adjust:1]; }
- (BOOL)accessibilityPerformDecrement { return [self adjust:-1]; }
@end

static NSDictionary<NSNumber *, MoiElement *> *nodes;
static __weak NSView *host;

static NSString *role_for(const MoiItem *item) {
    switch (item->role) {
        case MOI_BUTTON: return NSAccessibilityButtonRole;
        case MOI_CHECKBOX: case MOI_SWITCH: return NSAccessibilityCheckBoxRole;
        case MOI_RADIO: return NSAccessibilityRadioButtonRole;
        case MOI_FIELD: return (item->flags & MOI_MULTILINE) ? NSAccessibilityTextAreaRole : NSAccessibilityTextFieldRole;
        case MOI_SCROLL: return NSAccessibilityScrollAreaRole;
        case MOI_SLIDER: return NSAccessibilitySliderRole;
        case MOI_PROGRESS: return NSAccessibilityProgressIndicatorRole;
        case MOI_CHOICE: return NSAccessibilityPopUpButtonRole;
        default: return NSAccessibilityStaticTextRole;
    }
}

void moi_access_close(void) {
    for (MoiElement *node in nodes.allValues) node.itemID = 0;
    host.accessibilityChildren = nil;
    nodes = nil;
    host = nil;
}

void moi_access_publish(SDL_Window *window, const MoiItem *items, int count) {
    @autoreleasepool {
        NSWindow *win = (__bridge NSWindow *)SDL_GetPointerProperty(SDL_GetWindowProperties(window),
            SDL_PROP_WINDOW_COCOA_WINDOW_POINTER, NULL);
        NSView *view = win.contentView;
        if (!view) return;
        if (host != view) {
            moi_access_close();
            host = view;
            [view setAccessibilityElement:YES];
            view.accessibilityRole = NSAccessibilityGroupRole;
        }
        NSMutableDictionary *next = [NSMutableDictionary dictionaryWithCapacity:count];
        NSMutableArray *children = [NSMutableArray arrayWithCapacity:count];
        MoiElement *focus = nil;
        for (int i = 0; i < count; ++i) {
            const MoiItem *item = items + i;
            NSNumber *key = @(item->id);
            MoiElement *node = nodes[key] ?: [MoiElement new];
            if ((item->flags & MOI_FOCUSED) && !node.isAccessibilityFocused) focus = node;
            node.itemID = item->id;
            node.kind = item->role;
            node.flags = item->flags;
            node.bounds = item->bounds;
            node.host = view;
            node.accessibilityParent = view;
            node.accessibilityRole = role_for(item);
            node.accessibilitySubrole = (item->flags & MOI_SECRET) ? NSAccessibilitySecureTextFieldSubrole : nil;
            node.accessibilityLabel = [NSString stringWithUTF8String:item->name];
            id value = nil;
            if (!(item->flags & MOI_SECRET)) {
                if (item->role == MOI_CHECKBOX || item->role == MOI_RADIO || item->role == MOI_SWITCH)
                    value = @((item->flags & MOI_CHECKED) != 0);
                else if (item->role == MOI_SLIDER || item->role == MOI_PROGRESS) {
                    node.low = item->minimum;
                    node.high = item->maximum;
                    node.current = item->current;
                    node.accessibilityMinValue = @(node.low);
                    node.accessibilityMaxValue = @(node.high);
                    value = @(node.current);
                } else value = [NSString stringWithUTF8String:item->value];
            }
            BOOL changed = nodes[key] && ![value isEqual:node.accessibilityValue] && (value || node.accessibilityValue);
            node.accessibilityValue = value;
            next[key] = node;
            [children addObject:node];
            if (changed) NSAccessibilityPostNotification(node, NSAccessibilityValueChangedNotification);
        }
        for (NSNumber *key in nodes) if (!next[key]) nodes[key].itemID = 0;
        nodes = next;
        if (![view.accessibilityChildren isEqualToArray:children]) {
            view.accessibilityChildren = children;
            NSAccessibilityPostNotification(view, NSAccessibilityLayoutChangedNotification);
        }
        if (focus) NSAccessibilityPostNotification(focus, NSAccessibilityFocusedUIElementChangedNotification);
    }
}
