package org.moi.scheme;

import android.app.Activity;
import android.view.View;

// One instance per mounted key. All provider methods run on Android's UI
// thread. Keep callbacks short and release dialogs, jobs and views in close.
public interface MoiView {
    interface Channel {
        // Safe from any thread. False means disposed, oversized or queue full.
        boolean emit(String name, String data);
        // Marshal a short operation to the main thread while this mount lives.
        boolean onUi(Runnable work);
        // Gate presentation (and dock reservation) on a successful load.
        void ready(boolean visible);
        boolean alive();
    }
    View mount(Activity owner, Channel channel);
    void update(String settings, boolean rtl);
    default void configurationChanged(android.content.res.Configuration config) {}
    default void resume() {}
    default void pause() {}
    void close();
}
