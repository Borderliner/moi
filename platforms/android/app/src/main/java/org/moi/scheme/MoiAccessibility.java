package org.moi.scheme;

import android.graphics.Rect;
import android.os.Bundle;
import android.view.MotionEvent;
import android.view.View;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityManager;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityNodeProvider;
import static android.view.accessibility.AccessibilityNodeInfo.*;
import static android.view.accessibility.AccessibilityEvent.*;

// The SDL surface owns the virtual children. Only Android's UI thread
// touches this snapshot. Actions return through the SDL event queue.
final class MoiAccessibility extends AccessibilityNodeProvider {
    private static final int STRIDE = 10;
    private static final int SWITCH = 5, RADIO = 6, SLIDER = 7, PROGRESS = 8, CHOICE = 9;
    private static final String[] CLASSES = {"android.widget.TextView", "android.widget.Button",
            "android.widget.CheckBox", "android.widget.EditText", "android.widget.ScrollView",
            "android.widget.Switch", "android.widget.RadioButton", "android.widget.SeekBar",
            "android.widget.ProgressBar", "android.widget.Spinner"};
    private static final int NONE = Integer.MIN_VALUE;
    private final View host;
    private final AccessibilityManager manager;
    private int[] data = new int[0];
    private String[] strings = new String[0];
    private int reading = NONE, hovering = NONE, typing = NONE;

    MoiAccessibility(View surface) {
        host = surface;
        manager = surface.getContext().getSystemService(AccessibilityManager.class);
        surface.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_YES);
        surface.setAccessibilityDelegate(new View.AccessibilityDelegate() {
            @Override
            public AccessibilityNodeProvider getAccessibilityNodeProvider(View view) {
                return MoiAccessibility.this;
            }
        });
        surface.setOnHoverListener((v, event) -> explore(event));
    }

    private int index(int id) {
        for (int i = 0; i < data.length; i += STRIDE) if (data[i] == id) return i;
        return -1;
    }

    private Rect bounds(int i) {
        return new Rect(data[i+3], data[i+4], data[i+5], data[i+6]);
    }

    void replace(int[] next, String[] labels) {
        int old = typing;
        data = next;
        strings = labels;
        if (index(reading) < 0) reading = NONE;
        if (index(hovering) < 0) hovering = NONE;
        typing = NONE;
        for (int i = 0; i < data.length; i += STRIDE)
            if ((data[i+2] & 2) != 0) typing = data[i];
        if (manager.isEnabled()) {
            host.sendAccessibilityEvent(TYPE_WINDOW_CONTENT_CHANGED);
            if (typing != NONE && typing != old) send(typing, TYPE_VIEW_FOCUSED);
        }
    }

    private void send(int id, int type) {
        int i = index(id);
        if (i < 0 || !manager.isEnabled() || host.getParent() == null) return;
        AccessibilityEvent e = AccessibilityEvent.obtain(type);
        e.setSource(host, id);
        e.setPackageName(host.getContext().getPackageName());
        e.setClassName(CLASSES[data[i+1]]);
        e.setContentDescription(strings[i/STRIDE*2]);
        e.setEnabled((data[i+2] & 1) != 0);
        e.setChecked((data[i+2] & 8) != 0);
        host.getParent().requestSendAccessibilityEvent(host, e);
    }

    private boolean explore(MotionEvent e) {
        if (!manager.isTouchExplorationEnabled()) return false;
        int target = NONE;
        if (e.getAction() != MotionEvent.ACTION_HOVER_EXIT) {
            for (int i = 0; i < data.length; i += STRIDE)
                if (bounds(i).contains((int)e.getX(), (int)e.getY())) target = data[i];
        }
        if (hovering != target) {
            send(target, TYPE_VIEW_HOVER_ENTER);
            send(hovering, TYPE_VIEW_HOVER_EXIT);
            hovering = target;
        }
        return target != NONE;
    }

    @Override public AccessibilityNodeInfo createAccessibilityNodeInfo(int id) {
        if (id == HOST_VIEW_ID) {
            AccessibilityNodeInfo root = AccessibilityNodeInfo.obtain(host);
            host.onInitializeAccessibilityNodeInfo(root);
            for (int i = 0; i < data.length; i += STRIDE) root.addChild(host, data[i]);
            return root;
        }
        int i = index(id);
        if (i < 0) return null;
        int role = data[i+1], flags = data[i+2];
        boolean enabled = (flags & 1) != 0;
        AccessibilityNodeInfo node = AccessibilityNodeInfo.obtain();
        node.setSource(host, id);
        node.setParent(host);
        node.setPackageName(host.getContext().getPackageName());
        node.setClassName(CLASSES[role]);
        String name = strings[i/STRIDE*2];
        if (role == 3) {
            node.setText(strings[i/STRIDE*2+1]);
            node.setHintText(name);
            node.setContentDescription(name);
            node.setEditable(true);
            node.setPassword((flags & 64) != 0);
            node.setMultiLine((flags & 128) != 0);
            node.setContentInvalid((flags & 256) != 0);
        } else if (role == CHOICE) {
            node.setText(strings[i/STRIDE*2+1]);
            node.setContentDescription(name + ", " + strings[i/STRIDE*2+1]);
            if (enabled) node.addAction((flags & 4) == 0 ? ACTION_EXPAND : ACTION_COLLAPSE);
        } else node.setText(name);
        if (role == SLIDER || role == PROGRESS) {
            node.setRangeInfo(RangeInfo.obtain(RangeInfo.RANGE_TYPE_FLOAT,
                    Float.intBitsToFloat(data[i+7]), Float.intBitsToFloat(data[i+8]),
                    Float.intBitsToFloat(data[i+9])));
            if (role == SLIDER && enabled) node.addAction(AccessibilityAction.ACTION_SET_PROGRESS);
        }
        node.setEnabled(enabled);
        node.setFocusable(role != 0 && role != PROGRESS && enabled);
        node.setFocused(typing == id);
        node.setSelected((flags & 4) != 0);
        node.setCheckable(role == 2 || role == SWITCH || role == RADIO);
        node.setChecked((flags & 8) != 0);
        if ((role == 4 || role == SLIDER) && enabled) {
            node.setScrollable(true);
            if ((flags & 16) != 0) node.addAction(ACTION_SCROLL_BACKWARD);
            if ((flags & 32) != 0) node.addAction(ACTION_SCROLL_FORWARD);
            node.addAction(ACTION_FOCUS);
        }
        node.setClickable(role != 0 && role != 4 && role != SLIDER && role != PROGRESS && enabled);
        if (node.isClickable()) {
            node.addAction(ACTION_CLICK);
            node.addAction(ACTION_FOCUS);
        }
        node.setAccessibilityFocused(reading == id);
        node.addAction(reading == id ? ACTION_CLEAR_ACCESSIBILITY_FOCUS : ACTION_ACCESSIBILITY_FOCUS);
        Rect b = bounds(i);
        node.setBoundsInParent(b);
        int[] xy = new int[2];
        host.getLocationOnScreen(xy);
        b.offset(xy[0], xy[1]);
        node.setBoundsInScreen(b);
        Rect visible = new Rect();
        node.setVisibleToUser(host.getGlobalVisibleRect(visible) && Rect.intersects(b, visible));
        return node;
    }

    @Override public AccessibilityNodeInfo findFocus(int focus) {
        return createAccessibilityNodeInfo(focus == FOCUS_ACCESSIBILITY ? reading : typing);
    }

    @Override public boolean performAction(int id, int action, Bundle args) {
        if (id == HOST_VIEW_ID) return host.performAccessibilityAction(action, args);
        int i = index(id);
        if (i < 0) return false;
        if (action == ACTION_ACCESSIBILITY_FOCUS && reading != id) {
            send(reading, TYPE_VIEW_ACCESSIBILITY_FOCUS_CLEARED);
            reading = id;
            send(id, TYPE_VIEW_ACCESSIBILITY_FOCUSED);
            return true;
        }
        if (action == ACTION_CLEAR_ACCESSIBILITY_FOCUS && reading == id) {
            reading = NONE;
            send(id, TYPE_VIEW_ACCESSIBILITY_FOCUS_CLEARED);
            return true;
        }
        int role = data[i+1];
        if (role == PROGRESS) return false;
        if (role == CHOICE && (data[i+2] & 1) != 0 &&
                action == ((data[i+2] & 4) == 0 ? ACTION_EXPAND : ACTION_COLLAPSE))
            return MoiActivity.controlAction(id, true);
        if ((role == 4 || role == SLIDER) && action != ACTION_FOCUS) {
            int flags = data[i+2];
            if ((flags & 1) == 0) return false;
            if (role == SLIDER && action == AccessibilityAction.ACTION_SET_PROGRESS.getId() &&
                    args != null && args.containsKey(ACTION_ARGUMENT_PROGRESS_VALUE))
                return MoiActivity.progressAction(id, args.getFloat(ACTION_ARGUMENT_PROGRESS_VALUE));
            if (action == ACTION_SCROLL_FORWARD && (flags & 32) != 0)
                return MoiActivity.scrollAction(id, true);
            if (action == ACTION_SCROLL_BACKWARD && (flags & 16) != 0)
                return MoiActivity.scrollAction(id, false);
            return false;
        }
        if ((action == ACTION_CLICK || action == ACTION_FOCUS) && data[i+1] != 0 && (data[i+2] & 1) != 0)
            return MoiActivity.controlAction(id, action == ACTION_CLICK);
        return false;
    }
}
