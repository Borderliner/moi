// Register the actual unpacked executable for this user, without changing defaults.
#include "moi-title.h"
#ifdef MOI_FILE_APP
#include <SDL3/SDL.h>
#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int moi_register_files(bool enable) {
    const char *base = SDL_getenv("XDG_DATA_HOME");
    const char *home = SDL_getenv("HOME");
    bool xdg = base && *base == '/';
    if (!xdg && (!home || *home != '/')) return 1;
    char dir[PATH_MAX], path[PATH_MAX], tmp[PATH_MAX], exe[PATH_MAX];
    if (snprintf(dir, sizeof(dir), "%s%s/applications", xdg ? base : home,
                 xdg ? "" : "/.local/share") >= (int)sizeof(dir) ||
        snprintf(path, sizeof(path), "%s/%s.desktop", dir, MOI_FILE_APP) >= (int)sizeof(path) ||
        snprintf(tmp, sizeof(tmp), "%s.XXXXXX", path) >= (int)sizeof(tmp)) return 1;
    const char marker[] = "[Desktop Entry]\nX-moi-Handler=" MOI_FILE_APP "\n";
    FILE *old = fopen(path, "r");
    if (old) {
        char header[sizeof(marker)];
        bool ours = fread(header, 1, sizeof(marker) - 1, old) == sizeof(marker) - 1 &&
                    !memcmp(header, marker, sizeof(marker) - 1);
        fclose(old);
        if (!ours) return 1;
    } else if (errno != ENOENT) return 1;
    if (!enable) {
        if (unlink(path) && errno != ENOENT) return 1;
    } else {
        ssize_t size = readlink("/proc/self/exe", exe, sizeof(exe));
        if (size <= 0 || size >= (ssize_t)sizeof(exe)) return 1;
        exe[size] = 0;
        if (strpbrk(exe, "\r\n") || !SDL_CreateDirectory(dir)) return 1;
        int fd = mkstemp(tmp);
        if (fd < 0) return 1;
        FILE *out = fdopen(fd, "w");
        if (!out) { close(fd); unlink(tmp); return 1; }
        fprintf(out, "%sType=Application\nName=", marker);
        for (const char *p = MOI_TITLE; *p; ++p) {
            if (*p == '\\') fputc('\\', out);
            fputc(*p, out);
        }
        fputs("\nMimeType=" MOI_FILE_MIMES "\nExec=\"", out);
        // Desktop Entry escaping is decoded before Exec quoting and field codes.
        for (const char *p = exe; *p; ++p) {
            if (*p == '%') fputc('%', out);
            if (strchr("\"$\x60\\", *p)) fputs("\\\\", out);
            if (*p == '\\') fputc('\\', out);
            fputc(*p, out);
        }
        fputs("\" --open-file %f\nTerminal=false\n", out);
        bool failed = ferror(out);
        if (fclose(out) || failed || rename(tmp, path)) { unlink(tmp); return 1; }
    }
    const char *args[] = {"update-desktop-database", dir, NULL};
    SDL_Process *process = SDL_CreateProcess(args, false);
    if (process) {
        SDL_WaitProcess(process, true, NULL);
        SDL_DestroyProcess(process);
    }
    return 0;
}
#endif
