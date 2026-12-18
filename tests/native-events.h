// Runs in the isolated service probe, with no menus or intent filters.
int moi_test_events(void) {
    char message[MOI_ACTION_SIZE], expected[MOI_ACTION_SIZE];
    moi_queue_document("C:/music/Ten % (live).mp3");
    moi_queue_link("moi://next");
    moi_queue_document("");
    if (moi_events_next(message) != 11 || SDL_strcmp(moi_link(), "C:/music/Ten % (live).mp3")) return __LINE__;
    if (moi_events_next(message) != 7 || SDL_strcmp(moi_link(), "moi://next")) return __LINE__;
    moi_queue_link("");
    moi_queue_link("invalid uri");
    if (moi_events_pending()) return __LINE__;
    for (int i = 0; i < 33; ++i) moi_post_action("(menu bar %d)", i);
    for (int i = 0; i < 9; ++i) {
        SDL_snprintf(expected, sizeof(expected), "moi://%d", i);
        moi_queue_link(expected);
    }
    for (int i = 0; i < 8; ++i) {
        SDL_snprintf(expected, sizeof(expected), "moi://%d", i);
        if (moi_events_next(message) != 7 || SDL_strcmp(moi_link(), expected)) return __LINE__;
    }
    for (int i = 0; i < 48; ++i) {
        SDL_snprintf(expected, sizeof(expected), "(menu bar %d)", i);
        if (!moi_events_pending() || moi_events_next(message) != 8 || SDL_strcmp(message, expected))
            return __LINE__;
        if (i < 16) moi_post_action("(menu bar %d)", 32 + i);
    }
    return moi_events_pending() || moi_events_next(message) ? __LINE__ : 0;
}
