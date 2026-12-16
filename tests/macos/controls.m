#import <AppKit/AppKit.h>
#include <assert.h>
#include "accessibility/access.h"
#include "text/text.h"
#include "input/ui.h"
#include "runtime/integration.h"

static char command[64];
void moi_post_action(const char *format, int number) {
    SDL_snprintf(command, sizeof(command), format, number);
}

static void check_menu(void) {
    NSInteger previous = NSApp.mainMenu.numberOfItems;
    MoiMenuItem options[] = {{3, "Play"}, {8, "Pause"}};
    assert(moi_native_menu(MOI_BAR, "Playback", options, 2));
    assert(NSApp.mainMenu.numberOfItems == previous + 1);
    NSMenu *menu = NSApp.mainMenu.itemArray.lastObject.submenu;
    assert(menu.numberOfItems == 2);
    [menu performActionForItemAtIndex:1];
    assert(SDL_strcmp(command, "(menu bar 8)") == 0);
    assert(moi_native_menu(MOI_BAR, "Playback", NULL, 0));
    assert(NSApp.mainMenu.numberOfItems == previous);
}

void check_input(SDL_Window *, SDL_Renderer *);
void check_action(int, const char *);

int main(void) {
    @autoreleasepool {
        assert(SDL_Init(SDL_INIT_VIDEO));
        SDL_Window *win = SDL_CreateWindow("Controls", 400, 300, SDL_WINDOW_HIGH_PIXEL_DENSITY);
        assert(win);
        SDL_Renderer *ren = SDL_CreateRenderer(win, SDL_SOFTWARE_RENDERER);
        assert(ren);
        SDL_PumpEvents();
        check_input(win, ren);
        check_menu();
        double rect[2], caret[10];
        assert(moi_measure_text("A🎵B", "", 24, 400, rect));
        assert(moi_text_stops("A🎵B", "", 24, 4, caret));
        assert(rect[0] == caret[0] && rect[1] == caret[1]);
        assert(caret[4] == caret[6] && caret[5] == caret[7] && caret[4] < caret[5]);
        assert(!moi_text_stops("A🎵B", "", 24, 3, caret));
        assert(moi_text_stops("שלום", "", 24, 4, caret));
        assert(caret[2] > caret[3]);
        assert(moi_text_stops("aאבb", "", 24, 4, caret));
        assert(caret[3] < caret[4] && caret[7] < caret[8]);
        assert(fabs(caret[3] - caret[7]) < 0.01 && fabs(caret[4] - caret[8]) < 0.01);

        NSWindow *window = (__bridge NSWindow *)SDL_GetPointerProperty(SDL_GetWindowProperties(win),
            SDL_PROP_WINDOW_COCOA_WINDOW_POINTER, NULL);
        assert(window.isVisible);
        MoiItem items[] = {
            {1, MOI_BUTTON, MOI_ENABLED, {20, 10, 70, 30}, "Play", ""},
            {2, MOI_FIELD, MOI_SECRET | MOI_ENABLED, {20, 50, 90, 30}, "PIN", "1234"},
            {3, MOI_SLIDER, MOI_ENABLED, {20, 90, 90, 30}, "Volume", "", 0, 100, 50}
        };
        moi_access_publish(win, items, 3);
        NSArray *children = window.contentView.accessibilityChildren;
        assert(children.count == 3);
        NSAccessibilityElement *play = children[0], *pin = children[1], *volume = children[2];
        assert([play.accessibilityLabel isEqual:@"Play"] && play.accessibilityFrame.size.width == 70);
        assert([play accessibilityPerformPress]);
        check_action(1, "activate");
        assert(!pin.accessibilityValue && [pin.accessibilitySubrole isEqual:NSAccessibilitySecureTextFieldSubrole]);
        [pin setAccessibilityFocused:YES];
        check_action(2, "focus");
        assert([volume accessibilityPerformIncrement]);
        check_action(3, "set-progress");
        items[0].flags = 0;
        moi_access_publish(win, items, 1);
        assert(window.contentView.accessibilityChildren.firstObject == play);
        assert(![play accessibilityPerformPress] && ![volume accessibilityPerformIncrement]);
        moi_ui_destroy();
        moi_text_clear();
        SDL_DestroyRenderer(ren);
        SDL_DestroyWindow(win);
        SDL_Quit();
        puts("PASS Cocoa window, composition, Command keys, Unicode carets and accessibility actions");
    }
    return 0;
}
