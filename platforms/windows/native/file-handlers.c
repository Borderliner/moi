// Explicit per-user registration. Never write an extension's default or UserChoice.
#include "moi-title.h"
#ifdef MOI_FILE_APP
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shlobj.h>
#include <SDL3/SDL.h>
#include <wchar.h>

#define WIDE_(s) L##s
#define WIDE(s) WIDE_(s)
#define ID WIDE(MOI_FILE_APP)
#define PROGID ID L".Document"
#define CLASS L"Software\\Classes\\" PROGID
#define CAPS L"Software\\moi\\Handlers\\" ID L"\\Capabilities"
#define APPS L"Software\\RegisteredApplications"

static bool put(const wchar_t *path, const wchar_t *key, const wchar_t *value) {
    DWORD bytes = (DWORD)((wcslen(value) + 1) * sizeof(wchar_t));
    return RegSetKeyValueW(HKEY_CURRENT_USER, path, key, REG_SZ, value, bytes) == ERROR_SUCCESS;
}
static bool removed(LSTATUS result) {
    return result == ERROR_SUCCESS || result == ERROR_FILE_NOT_FOUND || result == ERROR_PATH_NOT_FOUND;
}

int moi_register_files(bool enable) {
    wchar_t exe[32768], command[32800];
    DWORD length = GetModuleFileNameW(NULL, exe, ARRAYSIZE(exe));
    if (!length || length >= ARRAYSIZE(exe)) return 1;
    if (swprintf(command, ARRAYSIZE(command), L"\"%ls\" --open-file \"%%1\"", exe) < 0) return 1;
    bool ok = true;
    if (enable) {
        wchar_t *name = (wchar_t *)SDL_iconv_string("UTF-16LE", "UTF-8", MOI_TITLE, sizeof(MOI_TITLE));
        ok = name && put(CLASS, NULL, name) &&
             put(CLASS L"\\shell\\open\\command", NULL, command) &&
             put(CLASS L"\\DefaultIcon", NULL, exe) &&
             put(CAPS, L"ApplicationName", name) && put(CAPS, L"ApplicationDescription", name);
        SDL_free(name);
        if (!ok) return 1;
    } else {
        wchar_t old[32800];
        DWORD size = sizeof(old);
        LSTATUS status = RegGetValueW(HKEY_CURRENT_USER, CLASS L"\\shell\\open\\command",
                                      NULL, RRF_RT_REG_SZ, NULL, old, &size);
        if (status != ERROR_SUCCESS) return removed(status) ? 0 : 1;
        if (_wcsicmp(old, command)) return 1; // Another installation owns this entry.
    }
    wchar_t extensions[] = WIDE(MOI_FILE_EXTENSIONS), *context = NULL;
    for (wchar_t *ext = wcstok_s(extensions, L";", &context); ext; ext = wcstok_s(NULL, L";", &context)) {
        wchar_t suffix[20], key[100];
        swprintf(suffix, ARRAYSIZE(suffix), L".%ls", ext);
        swprintf(key, ARRAYSIZE(key), L"Software\\Classes\\%ls\\OpenWithProgids", suffix);
        if (enable) {
            ok &= put(CAPS L"\\FileAssociations", suffix, PROGID);
            ok &= put(key, PROGID, L"");
        } else {
            ok &= removed(RegDeleteKeyValueW(HKEY_CURRENT_USER, key, PROGID));
        }
    }
    if (enable) {
        ok &= put(APPS, ID, CAPS);
    } else {
        ok &= removed(RegDeleteKeyValueW(HKEY_CURRENT_USER, APPS, ID));
        ok &= removed(RegDeleteTreeW(HKEY_CURRENT_USER, CLASS));
        ok &= removed(RegDeleteTreeW(HKEY_CURRENT_USER, L"Software\\moi\\Handlers\\" ID));
    }
    SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, NULL, NULL);
    return ok ? 0 : 1;
}
#endif
