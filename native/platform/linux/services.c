#include "platform/platform.h"
#include <gio/gio.h>

// GNOME schemas are optional on other desktops and headless hosts.
static GVariant *read_setting(const char *schema_name, const char *key) {
    GSettingsSchemaSource *source = g_settings_schema_source_get_default();
    if (!source) return NULL;
    g_autoptr(GSettingsSchema) schema = g_settings_schema_source_lookup(source, schema_name, TRUE);
    if (!schema || !g_settings_schema_has_key(schema, key)) return NULL;
    g_autoptr(GSettings) settings = g_settings_new_full(schema, NULL, NULL);
    return g_settings_get_value(settings, key);
}

double moi_platform_preference(int kind) {
    const char *interface = "org.gnome.desktop.interface";
    switch (kind) {
    case MOI_APPEARANCE: {
        g_autoptr(GVariant) value = read_setting(interface, "color-scheme");
        if (!value) return 0;
        const char *s = g_variant_get_string(value, NULL);
        return g_str_equal(s, "prefer-dark") ? 2 : g_str_equal(s, "prefer-light") ? 1 : 0;
    }
    case MOI_HIGH_CONTRAST: {
        g_autoptr(GVariant) value = read_setting("org.gnome.desktop.a11y.interface", "high-contrast");
        return value && g_variant_get_boolean(value);
    }
    case MOI_TEXT_SCALE: {
        g_autoptr(GVariant) value = read_setting(interface, "text-scaling-factor");
        return value ? g_variant_get_double(value) : 1;
    }
    default: return 0;
    }
}

int moi_ui_reduced(void) {
    g_autoptr(GVariant) value = read_setting("org.gnome.desktop.interface", "enable-animations");
    return value && !g_variant_get_boolean(value);
}

void moi_haptic(void) {}
int moi_request_permission(const char *name) { (void)name; return 0; }
int moi_permission_result(void) { return 0; }
