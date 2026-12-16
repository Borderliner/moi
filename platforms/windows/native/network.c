#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <winhttp.h>
#include "modules/network/network.h"

typedef struct {
    HINTERNET session, connection, request, socket;
    WINHTTP_WEB_SOCKET_BUFFER_TYPE type;
    HANDLE ready, closed;
    DWORD failure, bytes;
    const char *operation;
    ULONGLONG deadline;
    BOOL attached;
    unsigned char chunk[16384];
} Client;

static int failure(Transport *t, DWORD code) {
    snprintf(t->error, sizeof(t->error), "WinHTTP %s error %lu", ((Client *)t->state)->operation, (unsigned long)code);
    return -1;
}

// A worker issues one operation at a time. WinHTTP callbacks do not touch
// Chez and may still run between CloseHandle and HANDLE_CLOSING.
static void CALLBACK completed(HINTERNET h, DWORD_PTR context, DWORD event, void *info, DWORD size) {
    Client *c = (Client *)context;
    if (!c) return;
    switch (event) {
    case WINHTTP_CALLBACK_STATUS_HANDLE_CLOSING: SetEvent(c->closed); return;
    case WINHTTP_CALLBACK_STATUS_REQUEST_ERROR: c->failure = ((WINHTTP_ASYNC_RESULT *)info)->dwError; break;
    case WINHTTP_CALLBACK_STATUS_READ_COMPLETE:
        if (h == c->socket) {
            WINHTTP_WEB_SOCKET_STATUS *s = info;
            c->bytes = s->dwBytesTransferred;
            c->type = s->eBufferType;
        } else c->bytes = size;
        break;
    case WINHTTP_CALLBACK_STATUS_WRITE_COMPLETE:
    case WINHTTP_CALLBACK_STATUS_SHUTDOWN_COMPLETE:
    case WINHTTP_CALLBACK_STATUS_SENDREQUEST_COMPLETE:
    case WINHTTP_CALLBACK_STATUS_HEADERS_AVAILABLE: break;
    default: return;
    }
    SetEvent(c->ready);
}

static int wait_for(Transport *t, DWORD error) {
    Client *c = t->state;
    if (error != ERROR_SUCCESS && error != ERROR_IO_PENDING) return failure(t, error);
    ULONGLONG now = GetTickCount64();
    if (now >= c->deadline || WaitForSingleObject(c->ready, (DWORD)(c->deadline - now)) != WAIT_OBJECT_0) {
        c->failure = ERROR_TIMEOUT;
        return moi_net_fail(t, "network timeout");
    }
    return c->failure ? failure(t, c->failure) : 0;
}

void moi_net_close(Transport *t) {
    Client *c = t->state;
    if (!c) return;
    if (c->socket) {
        if (!c->failure) {
            c->deadline = GetTickCount64() + 500;
            wait_for(t, WinHttpWebSocketShutdown(c->socket, 1000, NULL, 0));
        }
        if (WinHttpCloseHandle(c->socket)) WaitForSingleObject(c->closed, INFINITE);
    }
    if (c->request && WinHttpCloseHandle(c->request) && c->attached)
        WaitForSingleObject(c->closed, INFINITE);
    if (c->connection) WinHttpCloseHandle(c->connection);
    if (c->session) WinHttpCloseHandle(c->session);
    if (c->ready) CloseHandle(c->ready);
    if (c->closed) CloseHandle(c->closed);
    free(c);
}

static int read_headers(Transport *t) {
    Client *c = t->state;
    DWORD status = 0, len = sizeof(status);
    if (!WinHttpQueryHeaders(c->request, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER,
                             NULL, &status, &len, NULL)) return failure(t, GetLastError());
    len = 0;
    WinHttpQueryHeaders(c->request, WINHTTP_QUERY_RAW_HEADERS_CRLF, NULL, NULL, &len, NULL);
    if (!len || len > 256 * 1024) return moi_net_fail(t, "invalid response headers");
    WCHAR *raw = malloc(len);
    if (!raw) return moi_net_fail(t, "cannot allocate headers");
    if (!WinHttpQueryHeaders(c->request, WINHTTP_QUERY_RAW_HEADERS_CRLF, NULL, raw, &len, NULL)) {
        DWORD code = GetLastError();
        free(raw);
        return failure(t, code);
    }
    WCHAR *first = wcschr(raw, L'\n');
    if (first) {
        ++first;
        int n = WideCharToMultiByte(CP_UTF8, 0, first, -1, NULL, 0, NULL, NULL);
        t->headers = n > 0 ? malloc(n) : NULL;
        if (!t->headers) {
            free(raw);
            return moi_net_fail(t, "cannot convert headers");
        }
        WideCharToMultiByte(CP_UTF8, 0, first, -1, (char *)t->headers, n, NULL, NULL);
        t->header_size = n - 1;
    }
    free(raw);
    return (int)status;
}

static int read_body(Transport *t) {
    Client *c = t->state;
    int capacity = 0;
    t->size = 0;
    for (;;) {
        if (c->socket) {
            if (wait_for(t, WinHttpWebSocketReceive(c->socket, c->chunk, sizeof(c->chunk),
                                                   NULL, NULL)) < 0) return -1;
            if (c->type == WINHTTP_WEB_SOCKET_CLOSE_BUFFER_TYPE) return 0;
        } else {
            if (wait_for(t, WinHttpReadData(c->request, c->chunk, sizeof(c->chunk), NULL)
                            ? ERROR_SUCCESS : GetLastError()) < 0) return -1;
            if (!c->bytes) return 0;
        }
        if (c->bytes > (DWORD)(t->limit - t->size)) return moi_net_fail(t, "response too large");
        int need = t->size + (int)c->bytes;
        if (capacity < need) {
            capacity = min(t->limit, max(need, capacity * 2));
            void *larger = realloc(t->output, capacity);
            if (!larger) return moi_net_fail(t, "cannot allocate response");
            t->output = larger;
        }
        if (c->bytes) memcpy(t->output + t->size, c->chunk, c->bytes);
        t->size = need;
        if (c->socket) {
            if (c->type == WINHTTP_WEB_SOCKET_UTF8_MESSAGE_BUFFER_TYPE) return 1;
            if (c->type == WINHTTP_WEB_SOCKET_BINARY_MESSAGE_BUFFER_TYPE) return 2;
        }
    }
}

int moi_net_execute(Transport *t) {
    Client *c = t->state = calloc(1, sizeof(Client));
    if (!c) return moi_net_fail(t, "cannot allocate client");
    c->deadline = GetTickCount64() + t->timeout;
    c->operation = "setup";
    c->ready = CreateEventW(NULL, FALSE, FALSE, NULL);
    c->closed = CreateEventW(NULL, FALSE, FALSE, NULL);
    if (!c->ready || !c->closed) return failure(t, GetLastError());
    WCHAR url[8193], host[256], method[16], path[8194], fields[32769];
    URL_COMPONENTS parts = { sizeof(parts) };
    parts.lpszHostName = host;
    parts.dwHostNameLength = ARRAYSIZE(host);
    parts.dwUrlPathLength = parts.dwExtraInfoLength = 1;
    if (!MultiByteToWideChar(CP_UTF8, 0, t->url, -1, url, ARRAYSIZE(url)) ||
        !MultiByteToWideChar(CP_UTF8, 0, t->method, -1, method, ARRAYSIZE(method)) ||
        !MultiByteToWideChar(CP_UTF8, 0, t->fields, -1, fields, ARRAYSIZE(fields)) ||
        !WinHttpCrackUrl(url, 0, 0, &parts)) return failure(t, GetLastError());
    if (parts.dwUrlPathLength) wcscpy_s(path, ARRAYSIZE(path), parts.lpszUrlPath);
    else {
        wcscpy_s(path, ARRAYSIZE(path), L"/");
        if (parts.dwExtraInfoLength) wcscat_s(path, ARRAYSIZE(path), parts.lpszExtraInfo);
    }
    DWORD access = parts.nScheme == INTERNET_SCHEME_HTTP ? WINHTTP_ACCESS_TYPE_NO_PROXY
                                                         : WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY;
    c->session = WinHttpOpen(L"moi", access, NULL, NULL, WINHTTP_FLAG_ASYNC);
    if (!c->session || !WinHttpSetTimeouts(c->session, t->timeout, t->timeout, t->timeout, t->timeout))
        return failure(t, GetLastError());
    c->connection = WinHttpConnect(c->session, host, parts.nPort, 0);
    if (!c->connection) return failure(t, GetLastError());
    DWORD flags = parts.nScheme == INTERNET_SCHEME_HTTPS ? WINHTTP_FLAG_SECURE : 0;
    BOOL upgrade = !strcmp(t->method, "WEBSOCKET");
    c->request = WinHttpOpenRequest(c->connection, upgrade ? L"GET" : method, path, NULL, NULL, NULL, flags);
    if (!c->request) return failure(t, GetLastError());
    c->operation = "options";
    if (upgrade && !WinHttpSetOption(c->request, WINHTTP_OPTION_UPGRADE_TO_WEB_SOCKET, NULL, 0))
        return failure(t, GetLastError());
    DWORD disabled = WINHTTP_DISABLE_COOKIES | WINHTTP_DISABLE_REDIRECTS | WINHTTP_DISABLE_AUTHENTICATION;
    if (!WinHttpSetOption(c->request, WINHTTP_OPTION_DISABLE_FEATURE, &disabled, sizeof(disabled)) ||
        (*fields && !WinHttpAddRequestHeaders(c->request, fields, (DWORD)-1, WINHTTP_ADDREQ_FLAG_ADD)) ||
        WinHttpSetStatusCallback(c->request, completed, WINHTTP_CALLBACK_FLAG_ALL_COMPLETIONS |
            WINHTTP_CALLBACK_FLAG_HANDLES | WINHTTP_CALLBACK_STATUS_SHUTDOWN_COMPLETE, 0) == WINHTTP_INVALID_STATUS_CALLBACK ||
        !WinHttpSetOption(c->request, WINHTTP_OPTION_CONTEXT_VALUE, &c, sizeof(c)))
        return failure(t, GetLastError());
    c->attached = TRUE;
    c->operation = "request";
    if (wait_for(t, WinHttpSendRequest(c->request, NULL, 0, t->input, t->length, t->length,
                                      (DWORD_PTR)c) ? ERROR_SUCCESS : GetLastError()) < 0 ||
        wait_for(t, WinHttpReceiveResponse(c->request, NULL) ? ERROR_SUCCESS : GetLastError()) < 0)
        return -1;
    int code = read_headers(t);
    if (upgrade) {
        if (code != 101) return moi_net_fail(t, "WebSocket upgrade rejected");
        c->operation = "upgrade";
        c->socket = WinHttpWebSocketCompleteUpgrade(c->request, (DWORD_PTR)c);
        if (!c->socket) return failure(t, GetLastError());
        // Retire the HTTP request before reusing its completion events.
        if (WinHttpCloseHandle(c->request)) WaitForSingleObject(c->closed, INFINITE);
        c->request = NULL;
        return code;
    }
    if (code < 0 || !strcmp(t->method, "HEAD")) return code;
    return read_body(t) < 0 ? -1 : code;
}

int moi_net_send(Transport *t, int text) {
    Client *c = t->state;
    c->deadline = GetTickCount64() + t->timeout;
    c->operation = "send";
    // WinHTTP requires a null pointer for an empty message.
    return wait_for(t, WinHttpWebSocketSend(c->socket,
        text ? WINHTTP_WEB_SOCKET_UTF8_MESSAGE_BUFFER_TYPE : WINHTTP_WEB_SOCKET_BINARY_MESSAGE_BUFFER_TYPE,
        t->input, t->length));
}

int moi_net_receive(Transport *t) {
    Client *c = t->state;
    c->deadline = GetTickCount64() + t->timeout;
    c->operation = "receive";
    return read_body(t);
}
