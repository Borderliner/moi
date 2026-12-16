#import <AppKit/AppKit.h>
#include <SDL3/SDL.h>
#include "platform/platform.h"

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
#ifdef MOI_CAMERA
#import <AVFoundation/AVFoundation.h>
#include "modules/camera/camera.h"

static SDL_AtomicInt permission;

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

int moi_permission_result(void) {
    int result = SDL_GetAtomicInt(&permission);
    if (result != MOI_GRANTED && result != MOI_DENIED) return 0;
    SDL_SetAtomicInt(&permission, 0);
    return result == MOI_GRANTED ? 1 : -1;
}
#else
int moi_permission_result(void) { return 0; }
#endif
