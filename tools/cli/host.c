/* Mechanism only. Scheme owns argv, paths, SDK policy and archive limits.
 * Chez's system/process take shell strings. Use the OS process API instead. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <zlib.h>
#ifdef _WIN32
#include <windows.h>
#include <bcrypt.h>
#define API __declspec(dllexport)
static wchar_t *wide(const char *text) {
    int n = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text, -1, NULL, 0);
    wchar_t *w = n ? calloc(n, sizeof(wchar_t)) : NULL;
    if (w) MultiByteToWideChar(CP_UTF8, 0, text, -1, w, n);
    return w;
}
API intptr_t cli_spawn(int argc, const char *args, const char *out, const char *in, int flags) {
    STARTUPINFOW si = { sizeof(si) };
    PROCESS_INFORMATION pi;
    SECURITY_ATTRIBUTES sa = { sizeof(sa), NULL, TRUE };
    HANDLE file = INVALID_HANDLE_VALUE, input = INVALID_HANDLE_VALUE;
    wchar_t *line = calloc(32768, sizeof(wchar_t));
    if (!line) return -1;
    size_t i = 0;
    for (int a = 0; a < argc; ++a, args += strlen(args) + 1) {
        wchar_t *w = wide(args);
        if (!w || i + 2 * wcslen(w) + 4 >= 32768) { free(w); free(line); return -1; }
        if (a) line[i++] = L' ';
        if (a && *w && !wcspbrk(w, L" \t\r\n\"")) {
            wcscpy(line + i, w);
            i += wcslen(w);
            free(w);
            continue;
        }
        line[i++] = L'"';
        int slashes = 0;
        for (size_t j = 0; w[j]; j++) {
            if (w[j] == L'"') for (int k = 0; k <= slashes; k++) line[i++] = L'\\';
            slashes = w[j] == L'\\' ? slashes + 1 : 0;
            line[i++] = w[j];
        }
        while (slashes-- > 0) line[i++] = L'\\';
        line[i++] = L'"';
        free(w);
    }
    if (*out) {
        wchar_t *name = wide(out);
        file = CreateFileW(name, GENERIC_WRITE, FILE_SHARE_READ, &sa, CREATE_ALWAYS, 0, NULL);
        free(name);
        if (file == INVALID_HANDLE_VALUE) { free(line); return -1; }
        si.dwFlags = STARTF_USESTDHANDLES;
        si.hStdInput = GetStdHandle(STD_INPUT_HANDLE);
        si.hStdError = GetStdHandle(STD_ERROR_HANDLE);
        si.hStdOutput = file;
    }
    if (*in) {
        wchar_t *name = wide(in);
        input = CreateFileW(name, GENERIC_READ, FILE_SHARE_READ, &sa, OPEN_EXISTING, 0, NULL);
        free(name);
        si.dwFlags = STARTF_USESTDHANDLES;
        si.hStdInput = input;
        si.hStdError = GetStdHandle(STD_ERROR_HANDLE);
        si.hStdOutput = *out ? file : GetStdHandle(STD_OUTPUT_HANDLE);
    }
    if (*out && (flags & 2)) si.hStdError = file;
    if (flags & 1) { si.dwFlags |= STARTF_USESHOWWINDOW; si.wShowWindow = SW_HIDE; }
    BOOL ok = (!*in || input != INVALID_HANDLE_VALUE) &&
              CreateProcessW(NULL, line, NULL, NULL, TRUE, 0, NULL, NULL, &si, &pi);
    free(line);
    if (*in && input != INVALID_HANDLE_VALUE) CloseHandle(input);
    if (*out) CloseHandle(file);
    if (!ok) return -1;
    CloseHandle(pi.hThread);
    return (intptr_t)pi.hProcess;
}
API int cli_pid(intptr_t job) { return GetProcessId((HANDLE)job); }
API void cli_stop(intptr_t job) { TerminateProcess((HANDLE)job, 1); }
API int cli_wait(intptr_t job, int block) {
    DWORD code;
    HANDLE h = (HANDLE)job;
    if (WaitForSingleObject(h, block ? INFINITE : 0) == WAIT_TIMEOUT) return -2;
    BOOL ok = GetExitCodeProcess(h, &code);
    CloseHandle(h);
    return ok ? (int)code : -1;
}
API intptr_t cli_lock(const char *name, int exclusive) {
    wchar_t *path = wide(name);
    HANDLE h = CreateFileW(path, GENERIC_READ | GENERIC_WRITE,
        exclusive ? 0 : FILE_SHARE_READ | FILE_SHARE_WRITE, NULL, OPEN_ALWAYS, 0, NULL);
    free(path);
    return (intptr_t)h;
}
API void cli_unlock(intptr_t fd) { CloseHandle((HANDLE)fd); }
API int cli_link(const char *name) {
    wchar_t *path = wide(name);
    DWORD attr = GetFileAttributesW(path);
    free(path);
    return attr != INVALID_FILE_ATTRIBUTES && (attr & FILE_ATTRIBUTE_REPARSE_POINT);
}
API int cli_digest(unsigned char *data, unsigned len, unsigned char *dest, int sha1) {
    BCRYPT_ALG_HANDLE alg;
    if (BCryptOpenAlgorithmProvider(&alg, sha1 ? BCRYPT_SHA1_ALGORITHM : BCRYPT_SHA256_ALGORITHM,
                                    NULL, 0)) return 0;
    NTSTATUS status = BCryptHash(alg, NULL, 0, data, len, dest, sha1 ? 20 : 32);
    BCryptCloseAlgorithmProvider(alg, 0);
    return !status;
}
#else
#include <fcntl.h>
#include <unistd.h>
#include <sys/file.h>
#include <sys/wait.h>
#include <errno.h>
#include <spawn.h>
#include <signal.h>
#define API
#ifdef __APPLE__
#include <crt_externs.h>
#include <CommonCrypto/CommonDigest.h>
#define environ (*_NSGetEnviron())
#define SHA1 CC_SHA1
#define SHA256 CC_SHA256
#else
extern char **environ;
extern unsigned char *SHA1(const void *, size_t, unsigned char *);
extern unsigned char *SHA256(const void *, size_t, unsigned char *);
#endif
API int cli_pid(intptr_t job) { return job; }
API void cli_stop(intptr_t job) { kill(job, SIGTERM); }
API intptr_t cli_spawn(int argc, char *args, const char *out, const char *in, int flags) {
    pid_t pid;
    char **argv = calloc(argc + 1, sizeof(char *));
    if (!argv) return -1;
    for (int i = 0; i < argc; i++, args += strlen(args) + 1) argv[i] = args;
    posix_spawn_file_actions_t actions;
    int err = posix_spawn_file_actions_init(&actions);
    if (err) { free(argv); return -1; }
    if (*out) err = posix_spawn_file_actions_addopen(&actions, 1, out, O_CREAT|O_TRUNC|O_WRONLY, 0600);
    if (!err && *out && (flags & 2)) err = posix_spawn_file_actions_adddup2(&actions, 1, 2);
    if (!err && *in) err = posix_spawn_file_actions_addopen(&actions, 0, in, O_RDONLY, 0);
    if (!err) err = posix_spawnp(&pid, argv[0], &actions, NULL, argv, environ);
    posix_spawn_file_actions_destroy(&actions);
    free(argv);
    return err ? -1 : pid;
}
API int cli_wait(intptr_t pid, int block) {
    int status, r;
    do r = waitpid(pid, &status, block ? 0 : WNOHANG); while (r < 0 && errno == EINTR);
    return r == 0 ? -2 : r < 0 ? -1 : WIFEXITED(status) ? WEXITSTATUS(status) : 1;
}
API intptr_t cli_lock(const char *path, int exclusive) {
    int fd = open(path, O_CREAT|O_RDWR|O_CLOEXEC|O_NOFOLLOW, 0600);
    if (fd < 0) return -1;
    if (flock(fd, (exclusive ? LOCK_EX : LOCK_SH) | LOCK_NB)) { close(fd); return -1; }
    return fd;
}
API void cli_unlock(intptr_t fd) { close(fd); }
API int cli_digest(unsigned char *data, unsigned len, unsigned char *dest, int sha1) {
    return (sha1 ? SHA1(data, len, dest) : SHA256(data, len, dest)) != NULL;
}
#endif

/* A portable way to test invalidation after edits with identical mtimes. */
#ifdef _WIN32
#include <sys/utime.h>
API int cli_set_mtime(const char *file, int64_t seconds) {
    wchar_t *path = wide(file);
    struct __utimbuf64 times = {seconds, seconds};
    int ok = path && _wutime64(path, &times) == 0;
    free(path);
    return ok;
}
#else
#include <utime.h>
API int cli_set_mtime(const char *file, int64_t seconds) {
    struct utimbuf times = {seconds, seconds};
    return utime(file, &times) == 0;
}
#endif

API unsigned cli_crc(unsigned char *data, unsigned n) { return crc32(0, data, n); }
API int cli_deflate(unsigned char *src, unsigned len, unsigned char *dest, unsigned cap, int pack) {
    z_stream z = {0};
    z.next_in = src;
    z.avail_in = len;
    z.next_out = dest;
    z.avail_out = cap;
    int r = pack ? deflateInit2(&z, 6, Z_DEFLATED, -15, 8, Z_DEFAULT_STRATEGY)
                 : inflateInit2(&z, -15);
    if (r != Z_OK) return -1;
    r = pack ? deflate(&z, Z_FINISH) : inflate(&z, Z_FINISH);
    if (pack) deflateEnd(&z); else inflateEnd(&z);
    return r == Z_STREAM_END && !z.avail_in ? (int)z.total_out : -1;
}
