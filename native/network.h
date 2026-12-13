#pragma once
#include <stdlib.h>
#include <stdio.h>
#include <string.h>

typedef struct {
    char *method, *url, *fields;
    int timeout, limit;
    unsigned char *input, *output, *headers;
    int length, size, header_size;
    char error[128];
    void *state;
} Transport;

int moi_net_fail(Transport *t, const char *reason);
int moi_net_execute(Transport *t);
int moi_net_send(Transport *t, int text);
int moi_net_receive(Transport *t);
void moi_net_close(Transport *t);
