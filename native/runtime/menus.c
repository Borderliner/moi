#include "runtime/integration.h"
#include "runtime/windows.h"
#include "rendering/media.h"
#include <scheme.h>

static MoiMenuItem items[64];
static SDL_Tray *tray;

static int moi_menu_item(int index, int id, const char *name) {
    if (index < 0 || index >= SDL_arraysize(items) || id < 1 || id > 65535) return 0;
    SDL_free(items[index].name);
    items[index].name = SDL_strdup(name);
    items[index].id = id;
    return items[index].name != NULL;
}

static void clear_items(void) {
    for (size_t i = 0; i < SDL_arraysize(items); ++i) {
        SDL_free(items[i].name);
        items[i].name = NULL;
    }
}

#ifndef __ANDROID__
static void SDLCALL chosen(void *user, SDL_TrayEntry *entry) {
    moi_post_action("(menu tray %d)", (int)(intptr_t)user);
}

static bool replace_tray(const char *file, const char *tip, int count) {
    SDL_Tray *next = NULL;
    if (count) {
        char *path = moi_asset_path(file);
        SDL_Surface *icon = path ? SDL_LoadPNG(path) : NULL;
        SDL_free(path);
        if (!icon) return false;
        next = SDL_CreateTray(icon, tip);
        SDL_DestroySurface(icon);
        if (!next) return false;
        SDL_TrayMenu *menu = SDL_CreateTrayMenu(next);
        for (int i = 0; i < count; ++i) {
            SDL_TrayEntry *entry = menu ? SDL_InsertTrayEntryAt(menu, -1, items[i].name, SDL_TRAYENTRY_BUTTON) : NULL;
            if (!entry) {
                SDL_DestroyTray(next);
                return false;
            }
            SDL_SetTrayEntryCallback(entry, chosen, (void *)(intptr_t)items[i].id);
        }
    }
    if (tray) SDL_DestroyTray(tray);
    tray = next;
    return true;
}
#endif

static int moi_menu_commit(int kind, const char *title, const char *icon, int count) {
    bool ok = false;
#ifndef __ANDROID__
    if (count >= 0 && count <= SDL_arraysize(items)) {
        for (int i = 0; i < count; ++i) if (!items[i].name) return 0;
        ok = kind == MOI_TRAY ? replace_tray(icon, title, count)
                              : moi_native_menu(kind, title, items, count);
    }
#endif
    clear_items();
    return ok;
}

void moi_menus_register(void) {
    Sforeign_symbol("moi_menu_item", (void *)moi_menu_item);
    Sforeign_symbol("moi_menu_commit", (void *)moi_menu_commit);
}

void moi_menus_shutdown(void) {
#ifndef __ANDROID__
    if (tray) SDL_DestroyTray(tray);
    tray = NULL;
    if (moi_primary_window()) moi_native_menu(MOI_BAR, "", NULL, 0);
#endif
    clear_items();
}
