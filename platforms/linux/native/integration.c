#include <gio/gio.h>
#include "runtime/integration.h"

#define BUS "org.freedesktop.Notifications"
#define PATH_NOTICES "/org/freedesktop/Notifications"

int moi_system_action(int op, int id, const char *title, const char *body) {
    static GHashTable *ids;
    if (op == MOI_NOTICE_STATUS) return 5; // Desktop policy is private to the notification daemon.
    if (op != MOI_NOTIFY && op != MOI_CANCEL_NOTICE) return 0;
    g_autoptr(GDBusConnection) bus = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, NULL);
    if (!bus) return 0;
    if (!ids) ids = g_hash_table_new(g_direct_hash, g_direct_equal);
    gpointer key = GINT_TO_POINTER(id);
    guint previous = GPOINTER_TO_UINT(g_hash_table_lookup(ids, key));
    if (op == MOI_CANCEL_NOTICE) {
        if (!previous) return 0;
        g_autoptr(GVariant) result = g_dbus_connection_call_sync(bus, BUS, PATH_NOTICES, BUS,
            "CloseNotification", g_variant_new("(u)", previous), G_VARIANT_TYPE_UNIT,
            G_DBUS_CALL_FLAGS_NONE, 1000, NULL, NULL);
        g_hash_table_remove(ids, key);
        return result != NULL;
    }
    g_autofree char *escaped = g_markup_escape_text(body, -1);
    const char *name = SDL_GetAppMetadataProperty(SDL_PROP_APP_METADATA_NAME_STRING);
    g_autoptr(GVariant) result = g_dbus_connection_call_sync(bus, BUS, PATH_NOTICES, BUS, "Notify",
        g_variant_new("(susss@as@a{sv}i)", name ? name : "moi", previous, "", title, escaped,
            g_variant_new_strv(NULL, 0), g_variant_new_array(G_VARIANT_TYPE("{sv}"), NULL, 0), -1),
        G_VARIANT_TYPE("(u)"), G_DBUS_CALL_FLAGS_NONE, 1000, NULL, NULL);
    if (!result) return 0;
    guint assigned = 0;
    g_variant_get(result, "(u)", &assigned);
    if (!assigned) return 5;
    g_hash_table_insert(ids, key, GUINT_TO_POINTER(assigned));
    return 1;
}

// GTK is optional. Only load it when an application requests a popup.
// SDL handles tray icons independently through the available desktop host.
#include <dlfcn.h>
static void *gtk;
static gpointer popup;
static gboolean chosen, done;
static void (*destroy_widget)(gpointer);

static void activated(gpointer item, gpointer data) {
    chosen = TRUE;
    moi_post_action("(menu context %d)", GPOINTER_TO_INT(data));
}
static void dismissed(gpointer menu, gpointer data) {
    if (!chosen) moi_post_action("(menu context cancelled)", 0);
    done = TRUE;
}

bool moi_menu_pump(void) {
    if (!popup) return false;
    for (int i = 0; i < 8 && !done && g_main_context_iteration(NULL, FALSE); ++i) {}
    if (done) {
        destroy_widget(popup);
        g_object_unref(popup);
        popup = NULL;
    }
    return popup != NULL;
}

bool moi_native_menu(int kind, const char *title, const MoiMenuItem *items, int count) {
    if (kind == MOI_BAR) {
        if (!count && popup) { done = TRUE; moi_menu_pump(); }
        return false;
    }
    if (popup) return false;
    if (!gtk) gtk = dlopen("libgtk-3.so.0", RTLD_LAZY | RTLD_LOCAL);
    if (!gtk) return false;
    gboolean (*init)(int *, char ***) = dlsym(gtk, "gtk_init_check");
    gpointer (*create)(void) = dlsym(gtk, "gtk_menu_new");
    gpointer (*button)(const char *) = dlsym(gtk, "gtk_menu_item_new_with_label");
    void (*append)(gpointer, gpointer) = dlsym(gtk, "gtk_menu_shell_append");
    void (*show)(gpointer) = dlsym(gtk, "gtk_widget_show_all");
    void (*open)(gpointer, gpointer, gpointer, gpointer, gpointer, guint, guint32) =
        dlsym(gtk, "gtk_menu_popup");
    destroy_widget = dlsym(gtk, "gtk_widget_destroy");
    if (!init || !create || !button || !append || !show || !open || !destroy_widget ||
        !init(NULL, NULL)) return false;
    popup = g_object_ref_sink(create());
    chosen = done = FALSE;
    for (int i = 0; i < count; ++i) {
        gpointer entry = button(items[i].name);
        g_signal_connect(entry, "activate", G_CALLBACK(activated), GINT_TO_POINTER(items[i].id));
        append(popup, entry);
    }
    g_signal_connect(popup, "selection-done", G_CALLBACK(dismissed), NULL);
    show(popup);
    open(popup, NULL, NULL, NULL, NULL, 0, 0);
    return true;
}
