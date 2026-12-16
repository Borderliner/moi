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
