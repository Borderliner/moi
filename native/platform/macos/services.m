#import <AppKit/AppKit.h>
#include "platform/platform.h"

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
int moi_permission_result(void) { return 0; }
