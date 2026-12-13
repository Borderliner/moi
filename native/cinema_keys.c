// Feed SDL keys to mpv's input.conf parser, including key sequences and
// held keys. The host owns the window and queue, not mpv's one-item playlist.
#include "playback.h"
#include <mpv/client.h>

static mpv_handle *target;
static char held[SDL_SCANCODE_COUNT][48];

static void release_all(void) {
    // libmpv 0.41 dereferences a missing key name. Release only keys that
    // we actually pressed, including when rotation drops keyboard focus.
    for (int i = 0; target && i < SDL_SCANCODE_COUNT; ++i) {
        if (!held[i][0]) continue;
        const char *args[] = {"keyup", held[i], NULL};
        mpv_command_async(target, 0, args);
    }
    SDL_zero(held);
}

void moi_cinema_keys(void *handle) {
    if (target == handle) return;
    release_all();
    target = handle;
    if (!target) return;
    const char *bindings =
        "f script-message moi leave\n"
        "ESC script-message moi leave\n"
        "ENTER script-message moi next\n"
        "> script-message moi next\n"
        "NEXT script-message moi next\n"
        "< script-message moi previous\n"
        "PREV script-message moi previous\n"
        "Shift+HOME script-message moi first\n"
        "Shift+END script-message moi last\n"
        "DEL script-message moi controls\n"
        "F8 script-message moi queue\n"
        "T script-message moi ontop\n"
        "q script-message moi quit\n"
        "Ctrl+w script-message moi quit\n"
        "Q script-message moi remember\n"
        // Imported paths belong to the app. Never bypass its local picker.
        "Ctrl+v script-message moi open\n";
    const char *define[] = {"define-section", "moi", bindings, "force", NULL};
    const char *enable[] = {"enable-section", "moi", NULL};
    mpv_command(target, define);
    mpv_command(target, enable);
}

static const char *special(SDL_Keycode code) {
    switch (code) {
    case SDLK_LEFT: return "LEFT";
    case SDLK_RIGHT: return "RIGHT";
    case SDLK_UP: return "UP";
    case SDLK_DOWN: return "DOWN";
    case SDLK_SPACE: return "SPACE";
    case SDLK_RETURN: case SDLK_KP_ENTER: return "ENTER";
    case SDLK_ESCAPE: return "ESC";
    case SDLK_BACKSPACE: return "BS";
    case SDLK_PAGEUP: return "PGUP";
    case SDLK_PAGEDOWN: return "PGDWN";
    case SDLK_HOME: return "HOME";
    case SDLK_END: return "END";
    case SDLK_DELETE: return "DEL";
    case SDLK_INSERT: return "INS";
    case SDLK_TAB: return "TAB";
    case SDLK_PAUSE: return "PAUSE";
    case SDLK_APPLICATION: return "MENU";
    case SDLK_KP_PLUS: return "KP_ADD";
    case SDLK_KP_MINUS: return "KP_SUBTRACT";
    case SDLK_KP_DIVIDE: return "KP_DIVIDE";
    case SDLK_KP_MULTIPLY: return "KP_MULTIPLY";
    case SDLK_KP_PERIOD: return "KP_DEC";
    case SDLK_KP_0: return "KP0";
    case SDLK_MEDIA_PLAY_PAUSE: return "PLAYPAUSE";
    case SDLK_MEDIA_PLAY: return "PLAYONLY";
    case SDLK_MEDIA_PAUSE: return "PAUSEONLY";
    case SDLK_MEDIA_REWIND: return "REWIND";
    case SDLK_MEDIA_FAST_FORWARD: return "FORWARD";
    case SDLK_MEDIA_NEXT_TRACK: return "NEXT";
    case SDLK_MEDIA_PREVIOUS_TRACK: return "PREV";
    case SDLK_MEDIA_STOP: return "STOP";
    case SDLK_VOLUMEUP: return "VOLUME_UP";
    case SDLK_VOLUMEDOWN: return "VOLUME_DOWN";
    case SDLK_MUTE: return "MUTE";
    default:
        if ((code >= SDLK_F1 && code <= SDLK_F12) || (code >= SDLK_F13 && code <= SDLK_F24))
            return SDL_GetKeyName(code);
        return NULL;
    }
}

bool moi_cinema_key_event(const SDL_Event *event) {
    if (!target) return false;
    if (event->type == SDL_EVENT_WINDOW_FOCUS_LOST || event->type == SDL_EVENT_WILL_ENTER_BACKGROUND)
        release_all();
    if (event->type != SDL_EVENT_KEY_DOWN && event->type != SDL_EVENT_KEY_UP) return false;
    const SDL_KeyboardEvent *key = &event->key;
    if (key->scancode >= SDL_SCANCODE_COUNT || key->key == SDLK_AC_BACK) return false;
    char *name = held[key->scancode];
    if (event->type == SDL_EVENT_KEY_UP) {
        if (!*name) return false;
        const char *args[] = {"keyup", name, NULL};
        mpv_command_async(target, 0, args);
        *name = 0;
        return true;
    }
    if (key->repeat) return *name != 0;
    SDL_Keymod mod = key->mod;
    const char *base = special(key->key);
    char printable[8];
    if (key->key >= SDLK_KP_1 && key->key <= SDLK_KP_9) {
        SDL_snprintf(printable, sizeof(printable), "KP%d", (int)(key->key - SDLK_KP_1 + 1));
        base = printable;
    }
    bool shift = (mod & SDL_KMOD_SHIFT) != 0;
    if (!base) {
        SDL_Keycode code = SDL_GetKeyFromScancode(key->scancode, mod & (SDL_KMOD_SHIFT | SDL_KMOD_CAPS), false);
        if (!code) code = key->key;
        if (code < 32 || code > 0x10ffff) return false;
        *SDL_UCS4ToUTF8(code, printable) = 0;
        base = code == '#' ? "SHARP" : printable;
        shift = false;  // already encoded in the printable Unicode character
    }
    SDL_snprintf(name, sizeof(held[0]), "%s%s%s%s%s", mod & SDL_KMOD_CTRL ? "Ctrl+" : "",
                 mod & SDL_KMOD_ALT ? "Alt+" : "", mod & SDL_KMOD_GUI ? "Meta+" : "",
                 shift ? "Shift+" : "", base);
    const char *args[] = {"keydown", name, NULL};
    mpv_command_async(target, 0, args);
    return true;
}

#ifdef MOI_SERVICE_PROBE
// Exercise the real key translation and focus-loss path, even in a hidden
// desktop window or on a touch-only emulator.
int moi_cinema_test_key(const char *key, int shift, int blur) {
    SDL_Event e = {0};
    e.type = SDL_EVENT_KEY_DOWN;
    e.key.key = SDL_GetKeyFromName(key);
    e.key.scancode = SDL_GetScancodeFromKey(e.key.key, NULL);
    e.key.mod = shift ? SDL_KMOD_SHIFT : SDL_KMOD_NONE;
    int handled = moi_cinema_key_event(&e);
    e.type = blur ? SDL_EVENT_WINDOW_FOCUS_LOST : SDL_EVENT_KEY_UP;
    moi_cinema_key_event(&e);
    return handled;
}
#endif
