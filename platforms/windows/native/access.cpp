#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <oleacc.h>
#include <commctrl.h>
#include <string>
#include <vector>
#include "accessibility/access.h"

namespace {
struct Control {
    int id, role, flags;
    SDL_Rect bounds;
    std::wstring name, value;
};

std::wstring wide(const char *text) {
    int n = MultiByteToWideChar(CP_UTF8, 0, text, -1, nullptr, 0);
    std::wstring s(n, 0);
    if (n) {
        MultiByteToWideChar(CP_UTF8, 0, text, -1, &s[0], n);
        s.resize(n-1);
    }
    return s;
}

HRESULT result(BSTR *out, const wchar_t *s) {
    *out = s ? SysAllocString(s) : nullptr;
    return !s ? S_FALSE : *out ? S_OK : E_OUTOFMEMORY;
}
void number(VARIANT *out, long n) {
    VariantInit(out);
    out->vt = VT_I4;
    out->lVal = n;
}

// The client object has simple, one-based MSAA children. The queued action
// uses the stable Scheme ID, never the transient enumeration index.
class Client final : public IAccessible {
    LONG refs = 1;
    Control *child(VARIANT id) {
        if (id.vt != VT_I4 || id.lVal < 1 || (size_t)id.lVal > children.size()) return nullptr;
        return &children[id.lVal-1];
    }
    bool self(VARIANT id) { return id.vt == VT_I4 && id.lVal == CHILDID_SELF; }
public:
    HWND window = nullptr;
    std::vector<Control> children;

    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void **out) override {
        *out = nullptr;
        if (riid != __uuidof(IUnknown) && riid != __uuidof(IDispatch) &&
            riid != __uuidof(IAccessible)) return E_NOINTERFACE;
        *out = static_cast<IAccessible *>(this);
        AddRef();
        return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return InterlockedIncrement(&refs); }
    ULONG STDMETHODCALLTYPE Release() override {
        LONG n = InterlockedDecrement(&refs);
        if (!n) delete this;
        return n;
    }
    HRESULT STDMETHODCALLTYPE GetTypeInfoCount(UINT *n) override { *n = 0; return S_OK; }
    HRESULT STDMETHODCALLTYPE GetTypeInfo(UINT,LCID,ITypeInfo **) override { return E_NOTIMPL; }
    HRESULT STDMETHODCALLTYPE GetIDsOfNames(REFIID,LPOLESTR *,UINT,LCID,DISPID *) override { return E_NOTIMPL; }
    HRESULT STDMETHODCALLTYPE Invoke(DISPID,REFIID,LCID,WORD,DISPPARAMS *,VARIANT *,EXCEPINFO *,UINT *) override {
        return E_NOTIMPL;
    }
    HRESULT STDMETHODCALLTYPE get_accParent(IDispatch **out) override {
        *out = nullptr;
        if (!window) return S_FALSE;
        return AccessibleObjectFromWindow(window, OBJID_WINDOW, __uuidof(IDispatch), (void **)out);
    }
    HRESULT STDMETHODCALLTYPE get_accChildCount(long *n) override {
        *n = (long)children.size();
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE get_accChild(VARIANT,IDispatch **out) override { *out = nullptr; return S_FALSE; }
    HRESULT STDMETHODCALLTYPE get_accName(VARIANT id,BSTR *out) override {
        if (self(id)) {
            wchar_t name[256] = {};
            if (window) GetWindowTextW(window, name, 256);
            return result(out, name);
        }
        Control *c = child(id);
        return result(out, c ? c->name.c_str() : nullptr);
    }
    HRESULT STDMETHODCALLTYPE get_accValue(VARIANT id,BSTR *out) override {
        Control *c = child(id);
        return result(out, c && (c->role == MOI_FIELD || c->role == MOI_SLIDER ||
                                 c->role == MOI_PROGRESS || c->role == MOI_CHOICE) ? c->value.c_str() : nullptr);
    }
    HRESULT STDMETHODCALLTYPE get_accRole(VARIANT id,VARIANT *out) override {
        static const long roles[] = {ROLE_SYSTEM_STATICTEXT, ROLE_SYSTEM_PUSHBUTTON,
                                     ROLE_SYSTEM_CHECKBUTTON, ROLE_SYSTEM_TEXT, ROLE_SYSTEM_PANE,
                                     ROLE_SYSTEM_CHECKBUTTON, ROLE_SYSTEM_RADIOBUTTON, ROLE_SYSTEM_SLIDER,
                                     ROLE_SYSTEM_PROGRESSBAR, ROLE_SYSTEM_COMBOBOX};
        Control *c = child(id);
        if (!c && !self(id)) return E_INVALIDARG;
        number(out, c ? roles[c->role] : ROLE_SYSTEM_CLIENT);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE get_accState(VARIANT id,VARIANT *out) override {
        Control *c = child(id);
        if (!c && !self(id)) return E_INVALIDARG;
        long state = 0;
        if (c) {
            if (!(c->flags & MOI_ENABLED)) state |= STATE_SYSTEM_UNAVAILABLE;
            else if (c->role != MOI_LABEL && c->role != MOI_PROGRESS) state |= STATE_SYSTEM_FOCUSABLE;
            if (c->flags & MOI_FOCUSED) state |= STATE_SYSTEM_FOCUSED;
            if (c->flags & MOI_CHECKED) state |= STATE_SYSTEM_CHECKED;
            if (c->role == MOI_CHOICE)
                state |= (c->flags & MOI_SELECTED) ? STATE_SYSTEM_EXPANDED : STATE_SYSTEM_COLLAPSED;
            else if (c->flags & MOI_SELECTED) state |= STATE_SYSTEM_SELECTED;
            if (c->flags & MOI_SECRET) state |= STATE_SYSTEM_PROTECTED;
        }
        number(out, state);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE get_accFocus(VARIANT *out) override {
        for (size_t i = 0; i < children.size(); ++i)
            if (children[i].flags & MOI_FOCUSED) { number(out, (long)i+1); return S_OK; }
        VariantInit(out);
        return S_FALSE;
    }
    HRESULT STDMETHODCALLTYPE get_accSelection(VARIANT *out) override { VariantInit(out); return S_FALSE; }
    HRESULT STDMETHODCALLTYPE get_accDefaultAction(VARIANT id,BSTR *out) override {
        Control *c = child(id);
        return result(out, !c || c->role == MOI_LABEL || c->role == MOI_PROGRESS ? nullptr :
                      c->role == MOI_SCROLL ? (c->flags & MOI_FORWARD ? L"Scroll forward" : L"Scroll back") :
                      c->role == MOI_FIELD ? L"Focus" : c->role == MOI_SLIDER ? L"Adjust" :
                      c->role == MOI_CHECKBOX || c->role == MOI_SWITCH ? L"Toggle" : L"Press");
    }
    HRESULT action(VARIANT id, bool activate) {
        Control *c = child(id);
        if (!window || !c || !(c->flags & MOI_ENABLED) || c->role == MOI_LABEL ||
            c->role == MOI_PROGRESS) return E_INVALIDARG;
        return moi_access_action(c->id, activate) ? S_OK : E_FAIL;
    }
    HRESULT STDMETHODCALLTYPE accDoDefaultAction(VARIANT id) override { return action(id, true); }
    HRESULT STDMETHODCALLTYPE accSelect(long flags,VARIANT id) override {
        return flags & SELFLAG_TAKEFOCUS ? action(id, false) : E_INVALIDARG;
    }
    HRESULT STDMETHODCALLTYPE accLocation(long *x,long *y,long *w,long *h,VARIANT id) override {
        RECT client;
        POINT offset = {};
        if (!window || !GetClientRect(window, &client) || !ClientToScreen(window, &offset)) return E_FAIL;
        Control *c = child(id);
        if (!c && !self(id)) return E_INVALIDARG;
        *x = offset.x + (c ? c->bounds.x : 0);
        *y = offset.y + (c ? c->bounds.y : 0);
        *w = c ? c->bounds.w : client.right;
        *h = c ? c->bounds.h : client.bottom;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE accHitTest(long x,long y,VARIANT *out) override {
        POINT p = {x, y};
        RECT client;
        VariantInit(out);
        if (!window || !ScreenToClient(window, &p) || !GetClientRect(window, &client) ||
            !PtInRect(&client,p)) return S_FALSE;
        for (size_t i = children.size(); i > 0; --i) {
            SDL_Point point = {(int)p.x, (int)p.y};
            if (SDL_PointInRect(&point, &children[i-1].bounds)) { number(out, (long)i); return S_OK; }
        }
        number(out, CHILDID_SELF);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE accNavigate(long direction,VARIANT from,VARIANT *out) override {
        VariantInit(out);
        if (from.vt != VT_I4) return E_INVALIDARG;
        long i = direction == NAVDIR_FIRSTCHILD ? 1 :
                 direction == NAVDIR_LASTCHILD ? (long)children.size() :
                 direction == NAVDIR_PREVIOUS ? from.lVal-1 :
                 direction == NAVDIR_NEXT ? from.lVal+1 : 0;
        if (i < 1 || (size_t)i > children.size()) return S_FALSE;
        number(out, i);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE get_accDescription(VARIANT,BSTR *out) override { return result(out,nullptr); }
    HRESULT STDMETHODCALLTYPE get_accHelp(VARIANT,BSTR *out) override { return result(out,nullptr); }
    HRESULT STDMETHODCALLTYPE get_accKeyboardShortcut(VARIANT,BSTR *out) override { return result(out,nullptr); }
    HRESULT STDMETHODCALLTYPE get_accHelpTopic(BSTR *,VARIANT,long *) override { return E_NOTIMPL; }
    HRESULT STDMETHODCALLTYPE put_accName(VARIANT,BSTR) override { return E_NOTIMPL; }
    HRESULT STDMETHODCALLTYPE put_accValue(VARIANT id, BSTR text) override {
        Control *c = child(id);
        if (!c || c->role != MOI_SLIDER) return E_NOTIMPL;
        if (!window || !(c->flags & MOI_ENABLED) || !text || !*text) return E_INVALIDARG;
        wchar_t *end = nullptr;
        float value = wcstof(text, &end);
        if (end != text + SysStringLen(text)) return E_INVALIDARG;
        return moi_access_progress(c->id, value) ? S_OK : E_INVALIDARG;
    }
};

Client *client;
bool initialized;
LRESULT CALLBACK accessible(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp, UINT_PTR id, DWORD_PTR data) {
#ifdef MOI_SERVICE_PROBE
    // A background window cannot receive SDL keyboard focus. Inject only
    // the three fixture events, without taking focus from the desktop.
    if (msg == WM_APP + 31) {
        SDL_Event event{};
        if (wp == 'A') {
            event.type = SDL_EVENT_TEXT_INPUT;
            event.text.text = "A";
        } else if (wp == VK_TAB || wp == VK_END) {
            event.type = SDL_EVENT_KEY_DOWN;
            event.key.down = true;
            event.key.key = wp == VK_TAB ? SDLK_TAB : SDLK_END;
        } else return 0;
        return SDL_PushEvent(&event);
    }
#endif
    if (msg == WM_GETOBJECT && (LONG)lp == OBJID_CLIENT)
        return LresultFromObject(__uuidof(IAccessible), wp, reinterpret_cast<Client *>(data));
    return DefSubclassProc(hwnd, msg, wp, lp);
}
} // namespace

void moi_access_publish(SDL_Window *window, const MoiItem *items, int count) {
    HWND hwnd = (HWND)SDL_GetPointerProperty(SDL_GetWindowProperties(window),
                                             SDL_PROP_WINDOW_WIN32_HWND_POINTER, nullptr);
    if (!hwnd) return; // SDL dummy driver
    if (!client) {
        initialized = SUCCEEDED(OleInitialize(nullptr));
        client = new Client;
        client->window = hwnd;
        SetWindowSubclass(hwnd, accessible, 1, (DWORD_PTR)client);
    }
    std::vector<Control> next;
    for (int i = 0; i < count; ++i) {
        auto &c = items[i];
        next.push_back({c.id, c.role, c.flags, c.bounds, wide(c.name), wide(c.value)});
    }
    client->children.swap(next);
    bool reorder = next.size() != (size_t)count;
    for (int i = 0; !reorder && i < count; ++i) reorder = next[i].id != items[i].id;
    if (reorder) NotifyWinEvent(EVENT_OBJECT_REORDER, hwnd, OBJID_CLIENT, CHILDID_SELF);
    for (int i = 0; i < count; ++i) {
        auto &c = client->children[i];
        if (!reorder && next[i].name != c.name) NotifyWinEvent(EVENT_OBJECT_NAMECHANGE, hwnd, OBJID_CLIENT, i+1);
        if (!reorder && next[i].value != c.value) NotifyWinEvent(EVENT_OBJECT_VALUECHANGE, hwnd, OBJID_CLIENT, i+1);
        if (reorder || next[i].flags != c.flags) {
            NotifyWinEvent(EVENT_OBJECT_STATECHANGE, hwnd, OBJID_CLIENT, i+1);
            if (c.flags & MOI_FOCUSED) NotifyWinEvent(EVENT_OBJECT_FOCUS, hwnd, OBJID_CLIENT, i+1);
        }
    }
}

void moi_access_close(void) {
    if (!client) return;
    RemoveWindowSubclass(client->window, accessible, 1);
    client->window = nullptr;
    client->Release();
    client = nullptr;
    if (initialized) OleUninitialize();
}
