#include "modules/playback/playback.h"
#include <glib/gstdio.h>
#include <gdk-pixbuf/gdk-pixbuf.h>
#include <MediaInfoDLL/MediaInfoDLL_Static.h>

// The Scheme caller reuses the UTF-8 input buffer for NUL-separated results.
static bool append(char **cursor, char *end, const char *value) {
    size_t size = strlen(value) + 1;
    if (size > (size_t)(end - *cursor)) return false;
    memcpy(*cursor, value, size);
    *cursor += size;
    return true;
}

int moi_player_directory(void *buffer, int length, int capacity, int versioned) {
    g_autofree char *path = g_strndup(buffer, length);
    g_autoptr(GDir) dir = g_dir_open(path, 0, NULL);
    if (!dir) return 0;
    char *cursor = buffer, *end = cursor + capacity;
    const char *name;
    while ((name = g_dir_read_name(dir))) {
        if (!g_utf8_validate(name, -1, NULL)) continue;
        g_autofree char *file = g_build_filename(path, name, NULL);
        GStatBuf st;
        if (g_lstat(file, &st) || !(S_ISDIR(st.st_mode) || S_ISREG(st.st_mode))) continue;
        if (!append(&cursor, end, S_ISDIR(st.st_mode) ? "d" : "f") ||
            !append(&cursor, end, file) || !append(&cursor, end, name)) return 0;
        if (versioned) {
            if (S_ISDIR(st.st_mode)) {
                if (!append(&cursor, end, "")) return 0;
                continue;
            }
            char token[128];
            g_snprintf(token, sizeof token, "%lu:%lu:%ld:%ld:%ld", st.st_dev,
                       st.st_ino, st.st_mtim.tv_sec, st.st_mtim.tv_nsec, st.st_size);
            if (!append(&cursor, end, token)) return 0;
        }
    }
    return append(&cursor, end, "") ? cursor - (char *)buffer : 0;
}

// Keep metadata independent of a provider's private FFmpeg ABI. Some
// libmpv builds export their embedded FFmpeg symbols to the process.
static void *inspect(const void *buffer, int length, bool cover) {
    g_autofree char *file = g_strndup(buffer, length);
    if (!g_file_test(file, G_FILE_TEST_IS_REGULAR)) return NULL;
    g_autofree char *path = g_canonicalize_filename(file, NULL);
    void *info = MediaInfo_New();
    if (!info) return NULL;
    MediaInfo_Option(info, "CharSet", "UTF-8");
    MediaInfo_Option(info, "File_TestContinuousFileNames", "0");
    MediaInfo_Option(info, "File_TestDirectory", "0");
    MediaInfo_Option(info, "File_TestReferencedFiles", "0");
    if (cover) MediaInfo_Option(info, "Cover_Data", "base64");
    if (!MediaInfo_Open(info, path)) {
        MediaInfo_Delete(info);
        return NULL;
    }
    return info;
}

static const char *field(void *info, const char *name) {
    const char *value = MediaInfo_Get(info, MediaInfo_Stream_General, 0, name,
                                      MediaInfo_Info_Text, MediaInfo_Info_Name);
    return value ? value : "";
}

int moi_player_tags(void *buffer, int length, int capacity) {
    void *info = inspect(buffer, length, false);
    if (!info) return 0;
    const char *keys[] = {"Title", "Performer", "Album", "Duration"};
    char *cursor = buffer, *end = cursor + capacity;
    bool ok = true;
    for (unsigned i = 0; i < G_N_ELEMENTS(keys); ++i)
        ok &= append(&cursor, end, field(info, keys[i]));
    MediaInfo_Delete(info);
    return ok ? cursor - (char *)buffer : 0;
}

int moi_player_cover(void *buffer, int length, int side) {
    if (side < 1 || side > 1024) return 0;
    void *info = inspect(buffer, length, true);
    if (!info) return 0;
    const char *cover = field(info, "Cover_Data");
    gsize size = 0;
    g_autofree guchar *data = NULL;
    if (*cover && strlen(cover) <= 24 * 1024 * 1024)
        data = g_base64_decode(cover, &size);
    MediaInfo_Delete(info);
    // Keep untrusted album art away from document and vector loaders.
    if (size < 8 || (memcmp(data, "\xff\xd8\xff", 3) && memcmp(data, "\x89PNG\r\n\x1a\n", 8))) return 0;
    g_autoptr(GInputStream) stream = g_memory_input_stream_new_from_data(data, size, NULL);
    g_autoptr(GdkPixbuf) image = gdk_pixbuf_new_from_stream_at_scale(stream, side, side, FALSE, NULL, NULL);
    if (!image || gdk_pixbuf_get_width(image) != side || gdk_pixbuf_get_height(image) != side) return 0;
    g_autoptr(GdkPixbuf) rgba = gdk_pixbuf_add_alpha(image, FALSE, 0, 0, 0);
    if (!rgba) return 0;
    const guchar *pixels = gdk_pixbuf_read_pixels(rgba);
    int stride = gdk_pixbuf_get_rowstride(rgba);
    for (int row = 0; row < side; ++row)
        memcpy((char *)buffer + row * side * 4, pixels + row * stride, side * 4);
    return 1;
}
