#include "accessibility/access.h"
#include <atk/atk.h>
#include <atk-bridge.h>

// The AT-SPI bridge runs on the SDL thread. It only sees copied metadata.
// AT actions enqueue the same events as UI Automation and TalkBack.
typedef struct {
    AtkObject base;
    int index, id, flags;
    SDL_Rect bounds;
    double minimum, maximum, current;
} Node;
typedef AtkObjectClass NodeClass;

static AtkObject *app, *frame;
static SDL_Window *window;
static GPtrArray *children;
static bool tried, active;
static void component_init(AtkComponentIface *iface);
static void action_init(AtkActionIface *iface);
G_DEFINE_TYPE_WITH_CODE(Node, node, ATK_TYPE_OBJECT,
    G_IMPLEMENT_INTERFACE(ATK_TYPE_COMPONENT, component_init)
    G_IMPLEMENT_INTERFACE(ATK_TYPE_ACTION, action_init))

static gint count(AtkObject *obj) {
    if (obj == app) return frame ? 1 : 0;
    return obj == frame ? (int)children->len : 0;
}
static AtkObject *child(AtkObject *obj, gint i) {
    if (i < 0 || i >= count(obj)) return NULL;
    return g_object_ref(obj == app ? frame : (AtkObject *)children->pdata[i]);
}
static gint position(AtkObject *obj) { return ((Node *)obj)->index; }
static AtkStateSet *states(AtkObject *obj) {
    Node *node = (Node *)obj;
    AtkStateSet *set = atk_state_set_new();
    if (node->index < 0) {
        atk_state_set_add_state(set, ATK_STATE_DEFUNCT);
        return set;
    }
    atk_state_set_add_state(set, ATK_STATE_VISIBLE);
    atk_state_set_add_state(set, ATK_STATE_SHOWING);
    if (node->flags & MOI_ENABLED) {
        atk_state_set_add_state(set, ATK_STATE_ENABLED);
        atk_state_set_add_state(set, ATK_STATE_SENSITIVE);
    }
    if (node->id && obj->role != ATK_ROLE_LABEL && obj->role != ATK_ROLE_PROGRESS_BAR)
        atk_state_set_add_state(set, ATK_STATE_FOCUSABLE);
    if (node->flags & MOI_FOCUSED) atk_state_set_add_state(set, ATK_STATE_FOCUSED);
    if (node->flags & MOI_CHECKED) atk_state_set_add_state(set, ATK_STATE_CHECKED);
    if (node->flags & MOI_SELECTED) atk_state_set_add_state(set, ATK_STATE_SELECTED);
    if (node->flags & MOI_INVALID) atk_state_set_add_state(set, ATK_STATE_INVALID_ENTRY);
    return set;
}
static void node_class_init(NodeClass *klass) {
    klass->get_n_children = count;
    klass->ref_child = child;
    klass->get_index_in_parent = position;
    klass->ref_state_set = states;
}
static void node_init(Node *node) { node->flags = MOI_ENABLED; }

static void extents(AtkComponent *obj, gint *x, gint *y, gint *w, gint *h, AtkCoordType coord) {
    SDL_Rect rect = ((Node *)obj)->bounds;
    int left = 0, top = 0;
    if (window && coord == ATK_XY_SCREEN) SDL_GetWindowPosition(window, &left, &top);
    *x = rect.x + left; *y = rect.y + top;
    *w = rect.w; *h = rect.h;
}
static gboolean focus(AtkComponent *obj) {
    Node *n = (Node *)obj;
    return n->index >= 0 && n->id > 0 && (n->flags & MOI_ENABLED) && moi_access_action(n->id, false);
}
static void component_init(AtkComponentIface *iface) {
    iface->get_extents = extents;
    iface->grab_focus = focus;
}
static gint actions(AtkAction *obj) {
    Node *n = (Node *)obj;
    if (n->index < 0 || !n->id) return 0;
    switch (n->base.role) {
    case ATK_ROLE_LABEL: case ATK_ROLE_PROGRESS_BAR: case ATK_ROLE_SCROLL_PANE: return 0;
    case ATK_ROLE_SLIDER: return 2;
    default: return 1;
    }
}
static const gchar *action_name(AtkAction *obj, gint i) {
    if (i < 0 || i >= actions(obj)) return NULL;
    if (actions(obj) == 2) return i ? "decrement" : "increment";
    return "click";
}
static gboolean activate(AtkAction *obj, gint i) {
    Node *n = (Node *)obj;
    if (i < 0 || i >= actions(obj) || !(n->flags & MOI_ENABLED)) return FALSE;
    if (n->base.role == ATK_ROLE_SLIDER) {
        double step = (n->maximum - n->minimum) / 20;
        return moi_access_progress(n->id, (float)CLAMP(n->current + (i ? -step : step), n->minimum, n->maximum));
    }
    return moi_access_action(n->id, true);
}
static void action_init(AtkActionIface *iface) {
    iface->get_n_actions = actions;
    iface->get_name = action_name;
    iface->do_action = activate;
}

static AtkObject *root(void) { return app; }
static const char *toolkit(void) { return "moi"; }
static const char *version(void) { return SDL_GetRevision(); }
static AtkObject *create(AtkRole role, AtkObject *parent, const char *name) {
    AtkObject *obj = g_object_new(node_get_type(), NULL);
    atk_object_initialize(obj, NULL);
    atk_object_set_role(obj, role);
    atk_object_set_name(obj, name);
    if (parent) atk_object_set_parent(obj, parent);
    return obj;
}
static void start(SDL_Window *win) {
    tried = true;
    if (!g_getenv("DBUS_SESSION_BUS_ADDRESS") || g_strcmp0(g_getenv("NO_AT_BRIDGE"), "1") == 0) return;
    window = win;
    children = g_ptr_array_new_with_free_func(g_object_unref);
    app = create(ATK_ROLE_APPLICATION, NULL, SDL_GetWindowTitle(win));
    frame = create(ATK_ROLE_FRAME, app, SDL_GetWindowTitle(win));
    AtkUtilClass *util = g_type_class_ref(ATK_TYPE_UTIL);
    util->get_root = root;
    util->get_toolkit_name = toolkit;
    util->get_toolkit_version = version;
    g_type_class_unref(util);
    active = atk_bridge_adaptor_init(NULL, NULL) == 0;
}

static void remove_at(int i) {
    Node *old = g_ptr_array_steal_index(children, i);
    old->index = -1;
    g_signal_emit_by_name(frame, "children-changed::remove", i, old, NULL);
    atk_object_notify_state_change(ATK_OBJECT(old), ATK_STATE_DEFUNCT, TRUE);
    atk_object_set_parent(ATK_OBJECT(old), NULL);
    g_object_unref(old);
}

void moi_access_publish(SDL_Window *win, const MoiItem *items, int size) {
    static const AtkRole roles[] = {
        ATK_ROLE_LABEL, ATK_ROLE_PUSH_BUTTON, ATK_ROLE_CHECK_BOX, ATK_ROLE_ENTRY, ATK_ROLE_SCROLL_PANE,
        ATK_ROLE_TOGGLE_BUTTON, ATK_ROLE_RADIO_BUTTON, ATK_ROLE_SLIDER, ATK_ROLE_PROGRESS_BAR, ATK_ROLE_COMBO_BOX
    };
    if (!tried) start(win);
    if (!active) return;
    SDL_Rect *bounds = &((Node *)frame)->bounds;
    SDL_GetWindowSize(win, &bounds->w, &bounds->h);
    while ((int)children->len > size) remove_at(children->len - 1);
    for (int i = 0; i < size; ++i) {
        const MoiItem *item = &items[i];
        AtkRole role = item->flags & MOI_SECRET ? ATK_ROLE_PASSWORD_TEXT :
            ((unsigned)item->role < G_N_ELEMENTS(roles) ? roles[item->role] : ATK_ROLE_UNKNOWN);
        Node *n = i < (int)children->len ? children->pdata[i] : NULL;
        if (n && (n->id != item->id || n->base.role != role)) { remove_at(i); n = NULL; }
        bool added = !n;
        if (added) {
            n = (Node *)create(role, frame, item->name);
            n->id = item->id;
            n->index = i;
            g_ptr_array_insert(children, i, n);
        }
        AtkObject *obj = ATK_OBJECT(n);
        int changes = n->flags ^ item->flags;
        n->flags = item->flags;
        n->bounds = item->bounds;
        n->minimum = item->minimum;
        n->maximum = item->maximum;
        n->current = item->current;
        if (g_strcmp0(obj->name, item->name)) atk_object_set_name(obj, item->name);
        const char *value = item->flags & MOI_SECRET ? "" : item->value;
        if (g_strcmp0(obj->description, value)) atk_object_set_description(obj, value);
        if (added) g_signal_emit_by_name(frame, "children-changed::add", i, obj, NULL);
        if (changes & MOI_ENABLED) atk_object_notify_state_change(obj, ATK_STATE_ENABLED, !!(n->flags & MOI_ENABLED));
        if (changes & MOI_CHECKED) atk_object_notify_state_change(obj, ATK_STATE_CHECKED, !!(n->flags & MOI_CHECKED));
        if (changes & MOI_SELECTED) atk_object_notify_state_change(obj, ATK_STATE_SELECTED, !!(n->flags & MOI_SELECTED));
        if (changes & MOI_FOCUSED) atk_object_notify_state_change(obj, ATK_STATE_FOCUSED, !!(n->flags & MOI_FOCUSED));
    }
}

bool moi_access_pump(void) {
    if (active) for (int i = 0; i < 8 && g_main_context_iteration(NULL, FALSE); ++i) {}
    return active;
}
void moi_access_close(void) {
    if (active) atk_bridge_adaptor_cleanup();
    active = tried = false;
    window = NULL;
    g_clear_pointer(&children, g_ptr_array_unref);
    g_clear_object(&frame);
    g_clear_object(&app);
}
