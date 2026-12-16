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

static HMENU bar, commands;

static LRESULT CALLBACK menu_action(HWND window, UINT msg, WPARAM wp, LPARAM lp,
                                    UINT_PTR token, DWORD_PTR data) {
    if (msg == WM_MENUCOMMAND && commands && (HMENU)lp == commands) {
        UINT id = GetMenuItemID(commands, (int)wp);
        if (id > 0 && id <= 65535) moi_post_action("(menu bar %d)", (int)id);
        return 0;
    }
    return DefSubclassProc(window, msg, wp, lp);
}

static bool append_item(HMENU menu, UINT flags, UINT_PTR id, const char *name) {
    WCHAR *text = (WCHAR *)SDL_iconv_string("UTF-16LE", "UTF-8", name, SDL_strlen(name) + 1);
    bool ok = text && AppendMenuW(menu, flags, id, text);
    SDL_free(text);
    return ok;
}

bool moi_native_menu(int kind, const char *title, const MoiMenuItem *items, int count) {
    HWND window = primary();
    if (!window) return false;
    if (!count) {
        if (bar) {
            if (!SetMenu(window, NULL)) return false;
            RemoveWindowSubclass(window, menu_action, 1);
            DestroyMenu(bar);
            bar = commands = NULL;
            DrawMenuBar(window);
        }
        return true;
    }
    HMENU menu = CreatePopupMenu();
    if (!menu) return false;
    for (int i = 0; i < count; ++i) {
        if (!append_item(menu, MF_STRING, items[i].id, items[i].name)) {
            DestroyMenu(menu);
            return false;
        }
    }
    if (kind == MOI_CONTEXT) {
        POINT p;
        bool ok = GetCursorPos(&p);
        if (ok) {
            int id = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON,
                                    p.x, p.y, 0, window, NULL);
            moi_post_action(id ? "(menu context %d)" : "(menu context cancelled)", id);
        }
        DestroyMenu(menu);
        return ok;
    }
    MENUINFO info = {sizeof(info), MIM_STYLE, MNS_NOTIFYBYPOS};
    HMENU next = CreateMenu();
    if (!next || !SetMenuInfo(menu, &info) ||
        !append_item(next, MF_POPUP | MF_STRING, (UINT_PTR)menu, title)) {
        if (next) DestroyMenu(next);
        DestroyMenu(menu);
        return false;
    }
    if (!SetWindowSubclass(window, menu_action, 1, 0) || !SetMenu(window, next)) {
        DestroyMenu(next);
        return false;
    }
    if (bar) DestroyMenu(bar);
    bar = next;
    commands = menu;
    DrawMenuBar(window);
    return true;
}
