#include <scheme.h>
#include "peripherals.h"

// A clipboard can change between the size query and the byte copy. Hold
// exactly one SDL-owned snapshot until the second call.
static char *clipboard;
static int moi_clipboard_read(void *out, int capacity) {
    if (capacity < 0) {
        SDL_free(clipboard);
        clipboard = SDL_HasClipboardText() ? SDL_GetClipboardText() : NULL;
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

typedef struct Pad {
    SDL_JoystickID id;
    SDL_Gamepad *handle;
    struct Pad *next;
} Pad;
static Pad *opened;
static SDL_JoystickID *ids;
static int count;

static int moi_pad_count(void) {
    SDL_free(ids);
    ids = NULL;
    count = 0;
    if (!SDL_WasInit(SDL_INIT_GAMEPAD) && !SDL_InitSubSystem(SDL_INIT_GAMEPAD)) return 0;
    ids = SDL_GetGamepads(&count);
    return ids ? count : 0;
}

static SDL_JoystickID moi_pad_id(int index) {
    return ids && index >= 0 && index < count ? ids[index] : 0;
}

static const char *moi_pad_name(SDL_JoystickID id) {
    const char *name = SDL_GetGamepadNameForID(id);
    return name ? name : "";
}

static SDL_Gamepad *find_pad(SDL_JoystickID id) {
    for (Pad *p = opened; p; p = p->next)
        if (p->id == id) return p->handle;
    return NULL;
}

static int moi_pad_open(SDL_JoystickID id) {
    SDL_Gamepad *handle = find_pad(id);
    if (handle) return SDL_GamepadConnected(handle);
    Pad *p = SDL_malloc(sizeof(*p));
    if (!p) return 0;
    p->handle = SDL_OpenGamepad(id);
    if (!p->handle) {
        SDL_free(p);
        return 0;
    }
    p->id = id;
    p->next = opened;
    opened = p;
    return 1;
}

void moi_pad_close(SDL_JoystickID id) {
    for (Pad **link = &opened; *link; link = &(*link)->next) {
        Pad *p = *link;
        if (p->id == id) {
            *link = p->next;
            SDL_CloseGamepad(p->handle);
            SDL_free(p);
            return;
        }
    }
}

static int moi_pad_connected(SDL_JoystickID id) {
    SDL_Gamepad *pad = find_pad(id);
    return pad && SDL_GamepadConnected(pad);
}

static int moi_pad_pressed(SDL_JoystickID id, int button) {
    SDL_Gamepad *pad = find_pad(id);
    return pad && SDL_GamepadConnected(pad) && SDL_GetGamepadButton(pad, (SDL_GamepadButton)button);
}

static double moi_pad_axis(SDL_JoystickID id, int axis) {
    SDL_Gamepad *pad = find_pad(id);
    if (!pad || !SDL_GamepadConnected(pad)) return 0;
    Sint16 value = SDL_GetGamepadAxis(pad, (SDL_GamepadAxis)axis);
    return value / (value < 0 ? 32768.0 : 32767.0);
}

static int moi_pad_rumble(SDL_JoystickID id, double low, double high, int ms) {
    SDL_Gamepad *pad = find_pad(id);
    return pad && SDL_GamepadConnected(pad) &&
        SDL_RumbleGamepad(pad, (Uint16)(low * 65535), (Uint16)(high * 65535), (Uint32)ms);
}

void moi_peripherals_close(void) {
    while (opened) moi_pad_close(opened->id);
    SDL_free(ids);
    ids = NULL;
    count = 0;
    SDL_free(clipboard);
    clipboard = NULL;
}

#ifdef MOI_SERVICE_PROBE
#include "../tests/virtual-pad.h"
#endif
void moi_peripherals_register(void) {
#define BIND(name) Sforeign_symbol(#name, (void *)name)
    BIND(moi_clipboard_read); BIND(moi_clipboard_write); BIND(moi_clipboard_clear);
    BIND(moi_pad_count); BIND(moi_pad_id); BIND(moi_pad_name); BIND(moi_pad_open);
    BIND(moi_pad_close); BIND(moi_pad_connected); BIND(moi_pad_pressed); BIND(moi_pad_axis);
    BIND(moi_pad_rumble); BIND(moi_peripherals_close);
#ifdef MOI_SERVICE_PROBE
    BIND(moi_test_attach); BIND(moi_test_input); BIND(moi_test_detach);
    BIND(SDL_GetCurrentVideoDriver);
#endif
#undef BIND
}
