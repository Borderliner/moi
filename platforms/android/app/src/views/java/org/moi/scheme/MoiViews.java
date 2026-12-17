package org.moi.scheme;

import android.graphics.Rect;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.widget.FrameLayout;
import org.json.JSONArray;
import org.json.JSONException;

import java.lang.ref.WeakReference;
import java.nio.charset.StandardCharsets;
import java.util.LinkedHashMap;
import java.util.ArrayList;
import java.util.function.Function;

/** An activity-scoped layer above SDL. All geometry is in physical pixels. */
final class MoiViews implements MoiActivity.Host {
    private static native boolean post(byte[] utf8);
    private static final Handler UI = new Handler(Looper.getMainLooper());
    private final MoiActivity owner;
    private final View surface, content;
    private final FrameLayout root;
    private final int originalBottom;
    private final Function<String, MoiView> factory;
    private LinkedHashMap<Long, Slot> slots = new LinkedHashMap<>();
    private boolean foreground;

    MoiViews(MoiActivity owner, View surface, Function<String, MoiView> factory) {
        this.owner = owner;
        this.factory = factory;
        this.surface = surface;
        root = owner.findViewById(android.R.id.content);
        View branch = surface;
        while (branch.getParent() instanceof View && branch.getParent() != root) {
            branch = (View)branch.getParent();
        }
        content = branch;
        originalBottom = ((ViewGroup.MarginLayoutParams)content.getLayoutParams()).bottomMargin;
    }

    // A worker keeping only a Channel cannot keep the Activity alive.
    private static final class Ticket implements MoiView.Channel {
        final long id;
        final WeakReference<Slot> target;
        private boolean scheduled, show;
        private int pending;
        Ticket(long id, Slot slot) { this.id = id; target = new WeakReference<>(slot); }
        public boolean alive() { return target.get() != null; }
        public synchronized boolean onUi(Runnable work) {
            if (work == null || !alive() || pending >= 32) return false;
            pending++;
            boolean posted = UI.postAtTime(() -> {
                synchronized (this) { pending--; }
                Slot slot = target.get();
                if (slot != null) {
                    try { work.run(); } catch (RuntimeException bad) { slot.failed(); slot.show(false); }
                }
            }, this, android.os.SystemClock.uptimeMillis());
            if (!posted) pending--;
            return posted;
        }
        synchronized void cancel() {
            target.clear();
            UI.removeCallbacksAndMessages(this);
        }
        public boolean emit(String name, String data) {
            return name != null && !name.isEmpty() && name.length() <= 64 && data != null
                    && data.length() <= 4096 && send(name, data, 0, 0);
        }
        boolean send(String name, String data, int width, int height) {
            if (!alive()) return false;
            byte[] message = new JSONArray().put(id).put(name).put(data).put(width).put(height)
                    .toString().getBytes(StandardCharsets.UTF_8);
            return message.length < 4096 && post(message);
        }
        public synchronized void ready(boolean visible) {
            if (!alive()) return;
            show = visible;
            if (!scheduled) {
                scheduled = true;
                UI.post(this::apply);
            }
        }
        private synchronized void apply() {
            scheduled = false;
            Slot slot = target.get();
            if (slot != null) slot.show(show);
        }
    }

    private final class Slot {
        final Ticket channel;
        final FrameLayout frame = new FrameLayout(owner);
        final Rect bounds = new Rect(), clip = new Rect();
        final boolean dock;
        MoiView provider;
        View child;
        boolean ready, enabled, rtl, resumed;
        String config;
        int lastWidth = -1, lastHeight = -1;

        Slot(long id, String type, boolean dock) {
            this.dock = dock;
            channel = new Ticket(id, this);
            frame.setVisibility(View.GONE);
            try {
                provider = factory.apply(type);
                if (provider == null) throw new IllegalArgumentException();
                child = provider.mount(owner, channel);
                frame.addView(child);
                root.addView(frame, new FrameLayout.LayoutParams(0, 0, Gravity.TOP | Gravity.LEFT));
            } catch (RuntimeException bad) { failed(); }
        }
        void show(boolean value) {
            ready = value;
            layout();
        }
        void failed() {
            channel.emit("error", "Provider operation failed");
            dispose();
        }
        void sync(JSONArray item) throws JSONException {
            if (provider == null) return;
            String value = item.getString(2);
            boolean right = item.getBoolean(4);
            enabled = item.getBoolean(5);
            bounds.set(item.getInt(6), item.getInt(7), item.getInt(8), item.getInt(9));
            clip.set(item.getInt(10), item.getInt(11), item.getInt(12), item.getInt(13));
            try {
                if (!value.equals(config) || rtl != right) {
                    config = value;
                    rtl = right;
                    child.setLayoutDirection(rtl ? View.LAYOUT_DIRECTION_RTL : View.LAYOUT_DIRECTION_LTR);
                    provider.update(value, rtl);
                }
                lifecycle();
            } catch (RuntimeException bad) { failed(); }
        }
        void lifecycle() {
            if (provider == null || resumed == foreground) return;
            resumed = foreground;
            try {
                if (resumed) provider.resume(); else provider.pause();
            } catch (RuntimeException bad) { failed(); }
        }
        void dispose() {
            channel.cancel();
            root.removeView(frame);
            frame.removeAllViews();
            if (provider != null) {
                if (resumed) try { provider.pause(); } catch (RuntimeException ignored) {}
                try { provider.close(); } catch (RuntimeException ignored) {}
                provider = null;
                child = null;
            }
        }
        void measured(int w, int h) {
            float density = root.getResources().getDisplayMetrics().density;
            int width = Math.round(w / density), height = Math.round(h / density);
            if ((width != lastWidth || height != lastHeight)
                    && channel.send("size", "", width, height)) {
                lastWidth = width;
                lastHeight = height;
            }
        }
        void place(Rect visible, Rect full) {
            position(frame, visible.left, visible.top, visible.width(), visible.height());
            if (!dock) position(child, full.left - visible.left, full.top - visible.top, full.width(), full.height());
            frame.setVisibility(View.VISIBLE);
            measured(full.width(), full.height());
        }
    }

    private static void position(View v, int x, int y, int width, int height) {
        FrameLayout.LayoutParams p = (FrameLayout.LayoutParams)v.getLayoutParams();
        if (p.leftMargin == x && p.topMargin == y && p.width == width && p.height == height
                && p.gravity == (Gravity.LEFT | Gravity.TOP)) return;
        p.gravity = Gravity.LEFT | Gravity.TOP;
        p.leftMargin = x;
        p.topMargin = y;
        p.width = width;
        p.height = height;
        v.setLayoutParams(p);
    }

    @Override public void replace(byte[] utf8) {
        LinkedHashMap<Long, Slot> next = new LinkedHashMap<>();
        try {
            JSONArray scene = new JSONArray(new String(utf8, StandardCharsets.UTF_8));
            // Invalidate disappearing channels before mounting replacements.
            ArrayList<Long> oldOrder = new ArrayList<>(slots.keySet());
            for (int i = 0; i < scene.length(); i++) {
                long id = scene.getJSONArray(i).getLong(0);
                next.put(id, slots.remove(id));
            }
            for (Slot slot : slots.values()) slot.dispose();
            boolean reordered = !oldOrder.equals(new ArrayList<>(next.keySet()));
            slots = next;
            for (int i = 0; i < scene.length(); i++) {
                JSONArray item = scene.getJSONArray(i);
                long id = item.getLong(0);
                Slot slot = slots.get(id);
                if (slot == null) {
                    slot = new Slot(id, item.getString(1), item.getBoolean(3));
                    slots.put(id, slot);
                }
                slot.sync(item);
            }
            if (reordered) for (Slot slot : slots.values()) slot.frame.bringToFront();
        } catch (JSONException malformed) {
            throw new IllegalStateException("Invalid moi view scene", malformed);
        }
        layout();
    }

    private static int natural(int size) {
        return View.MeasureSpec.makeMeasureSpec(Math.max(0, size),
                size > 0 ? View.MeasureSpec.EXACTLY : View.MeasureSpec.UNSPECIFIED);
    }
    private final int[] origin = new int[2], offset = new int[2];
    private final Rect safe = new Rect(), clipped = new Rect(), box = new Rect();
    private boolean keyboard;
    private boolean available() {
        int w = root.getWidth(), h = root.getHeight();
        root.getLocationInWindow(origin);
        surface.getLocationInWindow(offset);
        offset[0] -= origin[0];
        offset[1] -= origin[1];
        safe.set(0, 0, w, h);
        if (!foreground || w == 0 || h == 0) return false;
        WindowInsets insets = root.getRootWindowInsets();
        if (Build.VERSION.SDK_INT >= 30 && insets != null) {
            keyboard = insets.isVisible(WindowInsets.Type.ime());
            android.graphics.Insets edges = insets.getInsets(WindowInsets.Type.systemBars()
                    | WindowInsets.Type.displayCutout() | WindowInsets.Type.mandatorySystemGestures()
                    | WindowInsets.Type.ime());
            View window = root.getRootView();
            return safe.intersect(edges.left - origin[0], edges.top - origin[1],
                    window.getWidth() - edges.right - origin[0], window.getHeight() - edges.bottom - origin[1]);
        } else {
            root.getWindowVisibleDisplayFrame(box);
            root.getLocationOnScreen(origin);
            box.offset(-origin[0], -origin[1]);
            keyboard = box.height() < root.getRootView().getHeight() * .8;
            return safe.intersect(box);
        }
    }
    @Override public void layout() {
        boolean visible = available();
        int reserve = 0;
        for (Slot slot : slots.values()) {
            if (!visible || !slot.enabled || !slot.ready || slot.child == null || (slot.dock && keyboard)) {
                slot.frame.setVisibility(View.GONE);
                continue;
            }
            if (slot.dock) {
                ViewGroup.LayoutParams p = slot.child.getLayoutParams();
                slot.child.measure(natural(p.width), natural(p.height));
                int w = slot.child.getMeasuredWidth(), h = slot.child.getMeasuredHeight();
                slot.measured(w, h);
                if (w <= 0 || h <= 0 || w > safe.width() || h >= safe.height()) {
                    slot.frame.setVisibility(View.GONE);
                    continue;
                }
                int x = safe.left + (safe.width() - w) / 2;
                box.set(x, safe.bottom - h, x + w, safe.bottom);
                reserve = root.getHeight() - box.top;
                slot.place(box, box);
            } else {
                box.set(slot.bounds);
                clipped.set(slot.clip);
                box.offset(offset[0], offset[1]);
                clipped.offset(offset[0], offset[1]);
                if (clipped.intersect(safe) && clipped.intersect(box)) slot.place(clipped, box);
                else slot.frame.setVisibility(View.GONE);
            }
        }
        ViewGroup.MarginLayoutParams p = (ViewGroup.MarginLayoutParams)content.getLayoutParams();
        int bottom = Math.max(originalBottom, reserve);
        if (p.bottomMargin != bottom) {
            p.bottomMargin = bottom;
            content.setLayoutParams(p);
        }
    }
    @Override public void changed(android.content.res.Configuration config) {
        for (Slot slot : slots.values()) {
            if (slot.provider == null) continue;
            try { slot.provider.configurationChanged(config); }
            catch (RuntimeException bad) { slot.failed(); }
        }
        layout();
    }
    @Override public void active(boolean value) {
        foreground = value;
        for (Slot slot : slots.values()) slot.lifecycle();
        layout();
    }
    @Override public void close() {
        for (Slot slot : slots.values()) slot.dispose();
        slots.clear();
        foreground = false;
        layout();
    }
}
