#include <scheme.h>
#include "input/peripherals.h"
#include "platform/platform.h"

// A clipboard can change between the size query and the byte copy. Hold
// exactly one SDL-owned snapshot until the second call.
static char *clipboard;
static int moi_clipboard_read(void *out, int capacity, int html) {
    if (capacity < 0) {
        SDL_free(clipboard);
        clipboard = html ? moi_read_html() : SDL_HasClipboardText() ? SDL_GetClipboardText() : NULL;
        if (!clipboard) return -1;
        size_t n = SDL_strlen(clipboard);
        if (n <= SDL_MAX_SINT32) return (int)n;
        SDL_free(clipboard);
        clipboard = NULL;
        return -1;
    }
    if (!clipboard) return -1;
    size_t n = SDL_strlen(clipboard);
    if (n <= (size_t)capacity) SDL_memcpy(out, clipboard, n);
    SDL_free(clipboard);
    clipboard = NULL;
    return n <= (size_t)capacity ? (int)n : -1;
}
static int moi_clipboard_write(const char *text) { return SDL_SetClipboardText(text); }
static int moi_clipboard_clear(void) { return SDL_ClearClipboardData(); }

void moi_peripherals_close(void) {
#ifdef MOI_GAMEPAD
    moi_gamepad_close();
#endif
    SDL_free(clipboard);
    clipboard = NULL;
}

void moi_peripherals_register(void) {
#define BIND(name) Sforeign_symbol(#name, (void *)name)
    BIND(moi_clipboard_read); BIND(moi_clipboard_write); BIND(moi_clipboard_clear); BIND(moi_put_html);
    BIND(moi_peripherals_close);
#undef BIND
}
