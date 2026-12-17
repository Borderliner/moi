#import <AppKit/AppKit.h>
#include <SDL3/SDL.h>
#include "runtime/platform.h"
#include "runtime/titlebar.h"

// Keep a titled, resizable NSWindow. AppKit continues to own the traffic
// lights, accessibility, native zoom, Spaces and the resize border.
bool moi_cocoa_titlebar(SDL_Window *window, bool enabled) {
    @autoreleasepool {
        NSWindow *win = (__bridge NSWindow *)SDL_GetPointerProperty(
            SDL_GetWindowProperties(window), SDL_PROP_WINDOW_COCOA_WINDOW_POINTER, NULL);
        if (!win || !(win.styleMask & NSWindowStyleMaskTitled)) return false;
        NSWindowStyleMask full = NSWindowStyleMaskFullSizeContentView;
        win.styleMask = enabled ? (win.styleMask | full) : (win.styleMask & ~full);
        win.titleVisibility = enabled ? NSWindowTitleHidden : NSWindowTitleVisible;
        win.titlebarAppearsTransparent = enabled;
        return true;
    }
}

int moi_put_html(const char *plain, const char *html) {
    @autoreleasepool {
        NSPasteboardItem *item = [NSPasteboardItem new];
        if (![item setString:@(plain) forType:NSPasteboardTypeString] ||
            ![item setString:@(html) forType:NSPasteboardTypeHTML]) return 0;
        NSPasteboard *board = NSPasteboard.generalPasteboard;
        [board clearContents];
        return [board writeObjects:@[item]];
    }
}
char *moi_read_html(void) {
    @autoreleasepool {
        NSString *s = [NSPasteboard.generalPasteboard stringForType:NSPasteboardTypeHTML];
        return s ? SDL_strdup(s.UTF8String) : NULL;
    }
}

double moi_platform_preference(int kind) {
    @autoreleasepool {
        switch (kind) {
        case MOI_APPEARANCE: {
            NSString *match = [NSApp.effectiveAppearance bestMatchFromAppearancesWithNames:
                               @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
            return !match ? 0 : [match isEqualToString:NSAppearanceNameDarkAqua] ? 2 : 1;
        }
        case MOI_HIGH_CONTRAST: return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast;
        case MOI_REDUCE_TRANSPARENCY: return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency;
        default: return 0;
        }
    }
}

int moi_ui_reduced(void) {
    return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
}

void moi_haptic(void) {
    [NSHapticFeedbackManager.defaultPerformer performFeedbackPattern:NSHapticFeedbackPatternGeneric
                                                     performanceTime:NSHapticFeedbackPerformanceTimeNow];
}

int moi_request_permission(const char *name) { (void)name; return 0; }
static SDL_AtomicInt permission;
#ifdef MOI_CAMERA
#import <AVFoundation/AVFoundation.h>
#include "modules/camera/camera.h"

int moi_camera_permission_status(void) {
    if (SDL_GetAtomicInt(&permission) || moi_capture_status() == PENDING) return MOI_BUSY;
    @autoreleasepool {
        // A missing usage description can cause macOS to terminate the process.
        NSString *usage = [NSBundle.mainBundle objectForInfoDictionaryKey:@"NSCameraUsageDescription"];
        if (![usage isKindOfClass:NSString.class] || !usage.length) return MOI_UNAVAILABLE;
        switch ([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo]) {
        case AVAuthorizationStatusAuthorized: return MOI_GRANTED;
        case AVAuthorizationStatusNotDetermined: return MOI_PROMPT;
        default: return MOI_DENIED;
        }
    }
}

int moi_request_camera_permission(void) {
    int status = moi_camera_permission_status();
    if (status == MOI_BUSY) return -1;
    if (status == MOI_UNAVAILABLE) return 0;
    SDL_SetAtomicInt(&permission, status);
    if (status == MOI_PROMPT) {
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted) {
            SDL_SetAtomicInt(&permission, granted ? MOI_GRANTED : MOI_DENIED);
        }];
    }
    return 1;
}

#endif

int moi_permission_result(void) {
    int result = SDL_GetAtomicInt(&permission);
    if (result != MOI_GRANTED && result != MOI_DENIED) return 0;
    SDL_SetAtomicInt(&permission, 0);
    return result == MOI_GRANTED ? 1 : -1;
}

#import <UserNotifications/UserNotifications.h>
#include "runtime/integration.h"

@interface MoiShare : NSObject <NSSharingServicePickerDelegate>
@property(strong) NSSharingServicePicker *picker;
@end
@implementation MoiShare
- (void)sharingServicePicker:(NSSharingServicePicker *)picker didChooseSharingService:(NSSharingService *)service {
    moi_post_action(service ? "(share selected)" : "(share cancelled)", 0);
    self.picker = nil;
}
@end

int moi_system_action(int op, int idNumber, const char *title, const char *body) {
    @autoreleasepool {
        if (op == MOI_SHARE) {
            static MoiShare *share;
            NSView *view = NSApp.keyWindow.contentView;
            if (!view) return 0;
            if (!share) share = [MoiShare new];
            if (share.picker) return 4;
            share.picker = [[NSSharingServicePicker alloc] initWithItems:@[@(body)]];
            share.picker.delegate = share;
            [share.picker showRelativeToRect:NSMakeRect(NSMidX(view.bounds), NSMidY(view.bounds), 1, 1)
                                      ofView:view preferredEdge:NSRectEdgeMinY];
            return 1;
        }
        if (!NSBundle.mainBundle.bundleIdentifier.length) return MOI_UNAVAILABLE;
        UNUserNotificationCenter *center = UNUserNotificationCenter.currentNotificationCenter;
        NSString *key = [NSString stringWithFormat:@"moi.%d", idNumber];
        switch (op) {
        case MOI_NOTICE_STATUS: {
            if (SDL_GetAtomicInt(&permission)) return MOI_BUSY;
            dispatch_semaphore_t ready = dispatch_semaphore_create(0);
            __block int result = MOI_UNAVAILABLE;
            [center getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *settings) {
                switch (settings.authorizationStatus) {
                case UNAuthorizationStatusNotDetermined: result = MOI_PROMPT; break;
                case UNAuthorizationStatusDenied: result = MOI_DENIED; break;
                default: result = MOI_GRANTED; break;
                }
                dispatch_semaphore_signal(ready);
            }];
            if (dispatch_semaphore_wait(ready, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC)))
                return MOI_UNAVAILABLE;
            return result;
        }
        case MOI_NOTICE_REQUEST:
            if (!SDL_CompareAndSwapAtomicInt(&permission, 0, MOI_PROMPT)) return -1;
            [center requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionSound
                                  completionHandler:^(BOOL granted, NSError *error) {
                SDL_SetAtomicInt(&permission, granted && !error ? MOI_GRANTED : MOI_DENIED);
            }];
            return 1;
        case MOI_NOTIFY: {
            UNMutableNotificationContent *content = [UNMutableNotificationContent new];
            content.title = @(title);
            content.body = @(body);
            [center addNotificationRequest:[UNNotificationRequest requestWithIdentifier:key
                                        content:content trigger:nil] withCompletionHandler:nil];
            return 1;
        }
        case MOI_CANCEL_NOTICE:
            [center removePendingNotificationRequestsWithIdentifiers:@[key]];
            [center removeDeliveredNotificationsWithIdentifiers:@[key]];
            return 1;
        default: return 0;
        }
    }
}

@interface MoiMenu : NSObject
@end
@implementation MoiMenu
- (void)barItem:(NSMenuItem *)item { moi_post_action("(menu bar %d)", (int)item.tag); }
- (void)popupItem:(NSMenuItem *)item { moi_post_action("(menu context %d)", (int)item.tag); }
@end

bool moi_native_menu(int kind, const char *title, const MoiMenuItem *items, int count) {
    @autoreleasepool {
        static MoiMenu *target;
        static NSMenuItem *group;
        if (kind == MOI_BAR) {
            if (!NSApp.mainMenu) return false;
            if (group.menu) [group.menu removeItem:group];
            group = nil;
            if (!count) return true;
        }
        if (!target) target = [MoiMenu new];
        NSMenu *menu = [[NSMenu alloc] initWithTitle:@(title)];
        SEL action = kind == MOI_BAR ? @selector(barItem:) : @selector(popupItem:);
        for (int i = 0; i < count; ++i) {
            NSMenuItem *item = [menu addItemWithTitle:@(items[i].name) action:action keyEquivalent:@""];
            item.tag = items[i].id;
            item.target = target;
        }
        if (kind == MOI_CONTEXT) {
            if (![menu popUpMenuPositioningItem:nil atLocation:NSEvent.mouseLocation inView:nil])
                moi_post_action("(menu context cancelled)", 0);
        } else {
            group = [NSApp.mainMenu addItemWithTitle:@(title) action:NULL keyEquivalent:@""];
            group.submenu = menu;
        }
        return true;
    }
}
