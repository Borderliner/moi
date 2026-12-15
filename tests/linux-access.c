// An independent AT-SPI client. Run each assertion in a fresh process so
// a missing event cannot be hidden by an earlier client's local cache.
#include <atspi/atspi.h>
#include <stdio.h>
#include <string.h>

static AtspiAccessible *find(AtspiAccessible *parent, const char *name, int depth) {
    if (!parent || !depth) return NULL;
    int count = atspi_accessible_get_child_count(parent, NULL);
    for (int i = 0; i < count; ++i) {
        AtspiAccessible *child = atspi_accessible_get_child_at_index(parent, i, NULL);
        if (!child) continue;
        char *title = atspi_accessible_get_name(child, NULL);
        if (title) fprintf(stderr, "[%s] ", title);
        int matches = title && !strcmp(title, name);
        g_free(title);
        if (matches) return child;
        AtspiAccessible *result = find(child, name, depth - 1);
        g_object_unref(child);
        if (result) return result;
    }
    return NULL;
}
int main(int argc, char **argv) {
    if (argc != 3 || atspi_init()) return 1;
    AtspiAccessible *desktop = atspi_get_desktop(0);
    AtspiAccessible *item = find(desktop, argv[2], 4);
    fprintf(stderr, "looking for %s\n", argv[2]);
    int ok = 0;
    if (item && !strcmp(argv[1], "read")) ok = 1;
    if (item && !strcmp(argv[1], "click")) {
        AtspiAction *action = atspi_accessible_get_action_iface(item);
        ok = action && atspi_action_do_action(action, 0, NULL);
        if (action) g_object_unref(action);
    }
    if (item && !strcmp(argv[1], "center")) {
        AtspiComponent *c = atspi_accessible_get_component_iface(item);
        AtspiRect *r = c ? atspi_component_get_extents(c, ATSPI_COORD_TYPE_WINDOW, NULL) : NULL;
        if (r && r->width > 0 && r->height > 0) {
            printf("%d %d\n", r->x + r->width / 2, r->y + r->height / 2);
            ok = 1;
        }
        g_free(r);
        if (c) g_object_unref(c);
    }
    if (item) g_object_unref(item);
    if (desktop) g_object_unref(desktop);
    atspi_exit();
    return ok ? 0 : 1;
}
