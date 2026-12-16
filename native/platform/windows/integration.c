#include <windows.h>
#include <commctrl.h>
#include <shellapi.h>
#include "runtime/integration.h"
#include "runtime/windows.h"

#define NOTICE_MESSAGE (WM_APP + 537)

static HWND primary(void) {
    return SDL_GetPointerProperty(SDL_GetWindowProperties(moi_primary_window()),
                                  SDL_PROP_WINDOW_WIN32_HWND_POINTER, NULL);
}

static LRESULT CALLBACK notices(HWND window, UINT msg, WPARAM wp, LPARAM lp,
                                UINT_PTR token, DWORD_PTR data) {
    if (msg == NOTICE_MESSAGE) {
        if (lp == NIN_BALLOONHIDE || lp == NIN_BALLOONTIMEOUT || lp == NIN_BALLOONUSERCLICK) {
            NOTIFYICONDATAW icon = {sizeof(icon), window, (UINT)wp};
            Shell_NotifyIconW(NIM_DELETE, &icon);
            if (lp == NIN_BALLOONUSERCLICK) SDL_RaiseWindow(moi_primary_window());
        }
        return 0;
    }
    if (msg == WM_NCDESTROY) RemoveWindowSubclass(window, notices, token);
    return DefSubclassProc(window, msg, wp, lp);
}

static void label(WCHAR *dest, size_t count, const char *text) {
    WCHAR *wide = (WCHAR *)SDL_iconv_string("UTF-16LE", "UTF-8", text, SDL_strlen(text) + 1);
    if (wide) {
        SDL_wcslcpy(dest, wide, count);
        if (IS_HIGH_SURROGATE(dest[count - 2])) dest[count - 2] = 0;
        SDL_free(wide);
    }
}

int moi_windows_share(HWND window, const char *title, const char *text);

int moi_system_action(int op, int id, const char *title, const char *body) {
    HWND window = primary();
    if (!window) return 0;
    if (op == MOI_SHARE) return moi_windows_share(window, title, body);
    if (op == MOI_NOTICE_STATUS) return 5; // No per-app authorization query for shell balloons.
    NOTIFYICONDATAW icon = {sizeof(icon), window, (UINT)id};
    if (op == MOI_CANCEL_NOTICE) return Shell_NotifyIconW(NIM_DELETE, &icon);
    if (op != MOI_NOTIFY || !SetWindowSubclass(window, notices, 1, 0)) return 0;
    icon.uFlags = NIF_INFO | NIF_ICON | NIF_MESSAGE;
    icon.uCallbackMessage = NOTICE_MESSAGE;
    icon.hIcon = (HICON)GetClassLongPtrW(window, GCLP_HICONSM);
    if (!icon.hIcon) icon.hIcon = LoadIconW(NULL, MAKEINTRESOURCEW(32512));
    icon.dwInfoFlags = NIIF_INFO;
    label(icon.szInfoTitle, SDL_arraysize(icon.szInfoTitle), title);
    label(icon.szInfo, SDL_arraysize(icon.szInfo), body);
    return (Shell_NotifyIconW(NIM_MODIFY, &icon) || Shell_NotifyIconW(NIM_ADD, &icon)) ? 1 : 5;
}
