#include <SDL3/SDL.h>
#include <scheme.h>
#include "input/clipboard.h"
#include "runtime/windows.h"
#include "platform/platform.h"

#ifdef _WIN32
#include <windows.h>
static UINT html_format(void) { return RegisterClipboardFormatW(L"HTML Format"); }

static bool put(UINT type, const void *data, size_t n) {
    HGLOBAL block = GlobalAlloc(GMEM_MOVEABLE, n);
    void *p = block ? GlobalLock(block) : NULL;
    if (p) {
        SDL_memcpy(p, data, n);
        GlobalUnlock(block);
        if (SetClipboardData(type, block)) return true;
    }
    if (block) GlobalFree(block);
    return false;
}

static int windows_html(const char *text, const char *html) {
    const char *prefix = "<html><body><!--StartFragment-->";
    const char *suffix = "<!--EndFragment--></body></html>";
    const char *format = "Version:1.0\r\nStartHTML:%010d\r\nEndHTML:%010d\r\nStartFragment:%010d\r\nEndFragment:%010d\r\n";
    char header[160];
    int start = SDL_snprintf(header, sizeof(header), format, 0, 0, 0, 0);
    int first = start + (int)SDL_strlen(prefix), last = first + (int)SDL_strlen(html);
    SDL_snprintf(header, sizeof(header), format, start, last + (int)SDL_strlen(suffix), first, last);
    char *value = NULL;
    int n = SDL_asprintf(&value, "%s%s%s%s", header, prefix, html, suffix);
    int count = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text, -1, NULL, 0);
    wchar_t *wide = count ? SDL_malloc(count * sizeof(*wide)) : NULL;
    if (wide) MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text, -1, wide, count);
    HWND owner = SDL_GetPointerProperty(SDL_GetWindowProperties(moi_primary_window()), SDL_PROP_WINDOW_WIN32_HWND_POINTER, NULL);
    int ok = 0;
    UINT type = html_format();
    if (type && owner && n > 0 && wide && OpenClipboard(owner)) {
        ok = EmptyClipboard() && put(CF_UNICODETEXT, wide, (SDL_wcslen(wide)+1)*sizeof(*wide))
            && put(type, value, n+1);
        CloseClipboard();
    }
    SDL_free(value);
    SDL_free(wide);
    return ok;
}

static char *windows_read(void) {
    char *result = NULL;
    if (!OpenClipboard(NULL)) return NULL;
    HANDLE h = GetClipboardData(html_format());
    SIZE_T size = h ? GlobalSize(h) : 0;
    const char *p = size && size <= 16777216 ? GlobalLock(h) : NULL;
    if (p) {
        // Clipboard memory belongs to another process. Bound the header
        // search and both UTF-8 byte offsets before copying the fragment.
        char header[513];
        size_t n = SDL_min(sizeof(header)-1, size);
        SDL_memcpy(header, p, n);
        header[n] = 0;
        char *a = SDL_strstr(header, "StartFragment:"), *b = SDL_strstr(header, "EndFragment:");
        if (a && b) {
            unsigned long start = SDL_strtoul(a+14, NULL, 10), end = SDL_strtoul(b+12, NULL, 10);
            if (start > 0 && start <= end && end <= size) result = SDL_strndup(p+start, end-start);
        }
        GlobalUnlock(h);
    }
    CloseClipboard();
    return result;
}
#endif

#if defined(MOI_LINUX) || defined(_WIN32)
// SDL supplies selection callbacks on X11, Wayland and the dummy test driver.
typedef struct { char *plain, *html; } Selection;
static const void *SDLCALL read_selection(void *ctx, const char *type, size_t *n) {
    Selection *s = ctx;
    const char *value = !SDL_strcmp(type, "text/html") ? s->html : s->plain;
    *n = SDL_strlen(value);
    return value;
}
static void SDLCALL free_selection(void *ctx) {
    Selection *s = ctx;
    SDL_free(s->plain);
    SDL_free(s->html);
    SDL_free(s);
}
int moi_put_html(const char *plain, const char *html) {
#ifdef _WIN32
    if (SDL_strcmp(SDL_GetCurrentVideoDriver(), "dummy")) return windows_html(plain, html);
#endif
    static const char *types[] = {"text/html", "text/plain;charset=utf-8", "text/plain", "UTF8_STRING"};
    Selection *s = SDL_calloc(1, sizeof(*s));
    if (!s) return 0;
    s->plain = SDL_strdup(plain);
    s->html = SDL_strdup(html);
    if (!s->plain || !s->html) { free_selection(s); return 0; }
    return SDL_SetClipboardData(read_selection, free_selection, s, types, SDL_arraysize(types));
}
char *moi_read_html(void) {
#ifdef _WIN32
    if (SDL_strcmp(SDL_GetCurrentVideoDriver(), "dummy")) return windows_read();
#endif
    size_t size = 0;
    void *bytes = SDL_GetClipboardData("text/html", &size);
    char *copy = bytes && size <= 16777216 ? SDL_strndup(bytes, size) : NULL;
    SDL_free(bytes);
    return copy;
}
#endif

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

void moi_clipboard_close(void) {
    SDL_free(clipboard);
    clipboard = NULL;
}

void moi_clipboard_register(void) {
#define BIND(name) Sforeign_symbol(#name, (void *)name)
    BIND(moi_clipboard_read); BIND(moi_clipboard_write); BIND(moi_clipboard_clear); BIND(moi_put_html);
#undef BIND
}
