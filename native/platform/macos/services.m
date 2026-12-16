#import <AppKit/AppKit.h>
#include "platform/platform.h"

int moi_ui_reduced(void) {
    return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
}

void moi_haptic(void) {
    [NSHapticFeedbackManager.defaultPerformer performFeedbackPattern:NSHapticFeedbackPatternGeneric
                                                     performanceTime:NSHapticFeedbackPerformanceTimeNow];
}

int moi_request_permission(const char *name) { (void)name; return 0; }
int moi_permission_result(void) { return 0; }
