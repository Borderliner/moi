#include "platform/platform.h"
#include <gio/gio.h>

int moi_ui_reduced(void) {
    // Desktop settings may be absent on minimal installations and WSLg.
    GSettingsSchemaSource *source = g_settings_schema_source_get_default();
    if (!source) return 0;
    GSettingsSchema *schema = g_settings_schema_source_lookup(source, "org.gnome.desktop.interface", TRUE);
    if (!schema) return 0;
    int reduced = 0;
    if (g_settings_schema_has_key(schema, "enable-animations")) {
        GSettings *settings = g_settings_new_full(schema, NULL, NULL);
        reduced = !g_settings_get_boolean(settings, "enable-animations");
        g_object_unref(settings);
    }
    g_settings_schema_unref(schema);
    return reduced;
}

void moi_haptic(void) {}
int moi_request_permission(const char *name) { (void)name; return 0; }
int moi_permission_result(void) { return 0; }
