#include <scheme.h>
#include "modules/network/network.h"

int moi_net_fail(Transport *t, const char *reason) {
    snprintf(t->error, sizeof(t->error), "%s", reason);
    return -1;
}

static void moi_net_free(Transport *t) {
    moi_net_close(t);
    free(t->input);
    free(t->output);
    free(t->headers);
    free(t);
}

static Transport *moi_net_create(const char *method, const char *url, const char *fields,
                                 int timeout, int limit) {
    size_t m = strlen(method) + 1, n = strlen(url) + 1, k = strlen(fields) + 1;
    Transport *t = calloc(1, sizeof(*t) + m + n + k);
    if (!t) return NULL;
    t->timeout = timeout;
    t->limit = limit;
    t->method = memcpy(t + 1, method, m);
    t->url = memcpy(t->method + m, url, n);
    t->fields = memcpy(t->url + n, fields, k);
    return t;
}

static int moi_net_upload(Transport *t, const unsigned char *bytes, int length) {
    free(t->input);
    t->input = NULL;
    if (length) {
        t->input = malloc(length);
        if (!t->input) return moi_net_fail(t, "cannot allocate upload");
        memcpy(t->input, bytes, length);
    }
    t->length = length;
    return 0;
}

static const char *moi_net_error(Transport *t) { return t->error; }
static int moi_net_size(Transport *t, int headers) { return headers ? t->header_size : t->size; }

static void moi_net_copy(Transport *t, int headers, unsigned char *out) {
    int length = moi_net_size(t, headers);
    if (length) memcpy(out, headers ? t->headers : t->output, length);
}

void moi_network_register(void) {
#define BIND(name) Sforeign_symbol(#name, (void *)name)
    BIND(moi_net_create); BIND(moi_net_upload); BIND(moi_net_execute); BIND(moi_net_free);
    BIND(moi_net_send); BIND(moi_net_receive);
    BIND(moi_net_size); BIND(moi_net_copy); BIND(moi_net_error);
#undef BIND
}
