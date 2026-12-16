#include "modules/network/network.h"
#include <stdbool.h>
#include <libsoup/soup.h>

// Each transport belongs to one Chez worker. Drive only that worker's
// private context, including during TLS negotiation and chunked reads.
typedef struct {
    GMainContext *context;
    SoupSession *session;
    SoupWebsocketConnection *socket;
    GCancellable *cancel;
    GAsyncResult *result;
    GQueue messages;
    size_t queued;
    bool closed;
} Client;

typedef struct {
    int type;
    GBytes *data;
} Message;

static void release_message(void *item) {
    Message *message = item;
    g_bytes_unref(message->data);
    g_free(message);
}

static gboolean expire(gpointer data) {
    Transport *t = data;
    Client *c = t->state;
    moi_net_fail(t, "network timeout");
    g_cancellable_cancel(c->cancel);
    return G_SOURCE_REMOVE;
}

static GSource *deadline(Transport *t) {
    Client *c = t->state;
    GSource *timer = g_timeout_source_new(t->timeout);
    g_source_set_callback(timer, expire, t, NULL);
    g_source_attach(timer, c->context);
    return timer;
}

static void ready(GObject *source, GAsyncResult *result, gpointer data) {
    (void)source;
    Client *c = data;
    c->result = g_object_ref(result);
}

static GAsyncResult *wait_result(Client *c) {
    // Even on timeout wait for cancellation to finish before freeing buffers.
    while (!c->result) g_main_context_iteration(c->context, TRUE);
    return g_steal_pointer(&c->result);
}

static void received(SoupWebsocketConnection *socket, gint type, GBytes *data, gpointer user) {
    (void)socket;
    Transport *t = user;
    Client *c = t->state;
    size_t size = g_bytes_get_size(data);
    if (size > (size_t)t->limit - c->queued || c->messages.length >= 32) {
        moi_net_fail(t, "WebSocket response too large");
        return;
    }
    Message *item = g_new(Message, 1);
    item->type = type == SOUP_WEBSOCKET_DATA_TEXT ? 1 : 2;
    item->data = g_bytes_ref(data);
    g_queue_push_tail(&c->messages, item);
    c->queued += size;
}

static void closed(SoupWebsocketConnection *socket, gpointer user) {
    Transport *t = user;
    Client *c = t->state;
    c->closed = true;
    if (soup_websocket_connection_get_close_code(socket) == SOUP_WEBSOCKET_CLOSE_TOO_BIG)
        moi_net_fail(t, "WebSocket response too large");
}

static void failed(SoupWebsocketConnection *socket, GError *error, gpointer user) {
    (void)socket;
    moi_net_fail(user, error->message);
}

static int upgrade(Transport *t, SoupMessage *msg) {
    Client *c = t->state;
    g_autoptr(GError) error = NULL;
    soup_session_websocket_connect_async(c->session, msg, NULL, NULL, G_PRIORITY_DEFAULT,
                                         c->cancel, ready, c);
    g_autoptr(GAsyncResult) result = wait_result(c);
    c->socket = soup_session_websocket_connect_finish(c->session, result, &error);
    if (!c->socket) return moi_net_fail(t, error->message);
    soup_websocket_connection_set_max_incoming_payload_size(c->socket, t->limit);
    g_signal_connect(c->socket, "message", G_CALLBACK(received), t);
    g_signal_connect(c->socket, "closed", G_CALLBACK(closed), t);
    g_signal_connect(c->socket, "error", G_CALLBACK(failed), t);
    return 101;
}

static int request(Transport *t, SoupMessage *msg) {
    Client *c = t->state;
    if (t->length) {
        g_autoptr(GBytes) bytes = g_bytes_new(t->input, t->length);
        soup_message_set_request_body_from_bytes(msg, NULL, bytes);
    }
    g_autoptr(GError) error = NULL;
    soup_session_send_async(c->session, msg, G_PRIORITY_DEFAULT, c->cancel, ready, c);
    g_autoptr(GAsyncResult) result = wait_result(c);
    g_autoptr(GInputStream) stream = soup_session_send_finish(c->session, result, &error);
    if (!stream) return moi_net_fail(t, error->message);
    SoupMessageHeadersIter it;
    soup_message_headers_iter_init(&it, soup_message_get_response_headers(msg));
    const char *name, *value;
    g_autoptr(GString) headers = g_string_new(NULL);
    while (soup_message_headers_iter_next(&it, &name, &value)) {
        g_string_append_printf(headers, "%s: %s\r\n", name, value);
        if (headers->len > 256 * 1024) return moi_net_fail(t, "response headers too large");
    }
    t->headers = malloc(headers->len + 1);
    if (!t->headers) return moi_net_fail(t, "cannot allocate response headers");
    memcpy(t->headers, headers->str, headers->len);
    t->header_size = headers->len;
    int capacity = 0;
    for (;;) {
        unsigned char chunk[16384];
        g_input_stream_read_async(stream, chunk, sizeof chunk, G_PRIORITY_DEFAULT, c->cancel, ready, c);
        g_autoptr(GAsyncResult) part = wait_result(c);
        gssize count = g_input_stream_read_finish(stream, part, &error);
        if (count < 0) return moi_net_fail(t, error->message);
        if (!count) return soup_message_get_status(msg);
        if (count > t->limit - t->size) return moi_net_fail(t, "response too large");
        if (count > capacity - t->size) {
            capacity = MIN(t->limit, MAX(capacity * 2, t->size + count));
            void *larger = realloc(t->output, capacity);
            if (!larger) return moi_net_fail(t, "cannot allocate response");
            t->output = larger;
        }
        memcpy(t->output + t->size, chunk, count);
        t->size += count;
    }
}

int moi_net_execute(Transport *t) {
    bool websocket = !strcmp(t->method, "WEBSOCKET");
    g_autoptr(SoupMessage) msg = soup_message_new(websocket ? "GET" : t->method, t->url);
    if (!msg) return moi_net_fail(t, "invalid URL");
    soup_message_add_flags(msg, SOUP_MESSAGE_NO_REDIRECT | SOUP_MESSAGE_DO_NOT_USE_AUTH_CACHE);
    SoupMessageHeaders *headers = soup_message_get_request_headers(msg);
    g_auto(GStrv) lines = g_strsplit(t->fields, "\r\n", -1);
    for (char **line = lines; *line && **line; ++line) {
        char *sep = strstr(*line, ": ");
        if (!sep) return moi_net_fail(t, "invalid header");
        *sep = 0;
        soup_message_headers_append(headers, *line, sep + 2);
    }
    Client *c = t->state = g_new0(Client, 1);
    c->context = g_main_context_new();
    g_autoptr(GMainContextPusher) owner = g_main_context_pusher_new(c->context);
    c->cancel = g_cancellable_new();
    c->session = soup_session_new();
    g_autoptr(GSource) timer = deadline(t);
    int status = websocket ? upgrade(t, msg) : request(t, msg);
    g_source_destroy(timer);
    if (g_cancellable_is_cancelled(c->cancel)) return moi_net_fail(t, "network timeout");
    return status;
}

int moi_net_send(Transport *t, int text) {
    Client *c = t->state;
    g_autoptr(GMainContextPusher) owner = g_main_context_pusher_new(c->context);
    if (soup_websocket_connection_get_state(c->socket) != SOUP_WEBSOCKET_STATE_OPEN)
        return moi_net_fail(t, "WebSocket closed");
    g_autoptr(GBytes) bytes = g_bytes_new(t->input, t->length);
    soup_websocket_connection_send_message(c->socket, text ? SOUP_WEBSOCKET_DATA_TEXT :
                                           SOUP_WEBSOCKET_DATA_BINARY, bytes);
    // Dispatch ready writes even when a caller sends several messages before reading.
    for (int i = 0; i < 16 && g_main_context_iteration(c->context, FALSE); ++i) {}
    return *t->error ? -1 : 0;
}

int moi_net_receive(Transport *t) {
    Client *c = t->state;
    g_autoptr(GMainContextPusher) owner = g_main_context_pusher_new(c->context);
    g_autoptr(GSource) timer = deadline(t);
    while (!c->messages.length && !c->closed && !*t->error)
        g_main_context_iteration(c->context, TRUE);
    g_source_destroy(timer);
    if (*t->error) return -1;
    Message *item = g_queue_pop_head(&c->messages);
    if (!item) return 0;
    int type = item->type;
    t->size = g_bytes_get_size(item->data);
    c->queued -= t->size;
    free(t->output);
    t->output = t->size ? malloc(t->size) : NULL;
    if (t->output) memcpy(t->output, g_bytes_get_data(item->data, NULL), t->size);
    release_message(item);
    return t->size && !t->output ? moi_net_fail(t, "cannot allocate message") : type;
}

void moi_net_close(Transport *t) {
    Client *c = t->state;
    if (!c) return;
    g_main_context_push_thread_default(c->context);
    if (c->socket) {
        g_signal_handlers_disconnect_by_data(c->socket, t);
        if (soup_websocket_connection_get_state(c->socket) == SOUP_WEBSOCKET_STATE_OPEN)
            soup_websocket_connection_close(c->socket, SOUP_WEBSOCKET_CLOSE_NORMAL, NULL);
        g_io_stream_close(soup_websocket_connection_get_io_stream(c->socket), NULL, NULL);
        g_object_unref(c->socket);
    }
    soup_session_abort(c->session);
    g_object_unref(c->session);
    g_object_unref(c->cancel);
    g_queue_clear_full(&c->messages, release_message);
    g_main_context_pop_thread_default(c->context);
    g_main_context_unref(c->context);
    g_free(c);
    t->state = NULL;
}
