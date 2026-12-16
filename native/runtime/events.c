#include "runtime/events.h"
#include "runtime/integration.h"
#ifdef MOI_SERVICE_PROBE
#include "../../tests/native-events.h"
#endif

// Callbacks can arrive before surface creation or while paused. Only
// the app thread reads the delivered strings. Preserve per-kind limits.
typedef struct {
    unsigned head, count, capacity, stride;
    char *data;
} Queue;

static char links[8][MOI_LINK_LENGTH + 1], current_link[MOI_LINK_LENGTH + 1];
static char actions[32][MOI_ACTION_SIZE];
#define QUEUE(storage) {0, 0, SDL_arraysize(storage), sizeof(storage[0]), (char *)storage}
static Queue intents = QUEUE(links), commands = QUEUE(actions);
static SDL_SpinLock lock;
static bool running;
static Uint32 wake_type;
#ifdef __ANDROID__
static SDL_Semaphore *input_ready;
static SDL_AtomicInt waiting;
#endif

static bool put(Queue *q, const char *text) {
    if (q->count == q->capacity) return false;
    unsigned tail = (q->head + q->count) % q->capacity;
    SDL_strlcpy(q->data + tail * q->stride, text, q->stride);
    ++q->count;
    return true;
}

static bool take(Queue *q, char *out) {
    if (!q->count) return false;
    SDL_strlcpy(out, q->data + q->head * q->stride, q->stride);
    q->head = (q->head + 1) % q->capacity;
    --q->count;
    return true;
}

void moi_events_start(void) {
#ifdef __ANDROID__
    SDL_Semaphore *ready = SDL_CreateSemaphore(0);
#endif
    wake_type = SDL_RegisterEvents(1);
    SDL_LockSpinlock(&lock);
#ifdef __ANDROID__
    input_ready = ready;
#endif
    running = true;
    SDL_UnlockSpinlock(&lock);
}

void moi_events_stop(void) {
    // Remove the SDL lifecycle watch before releasing its semaphore.
    SDL_LockSpinlock(&lock);
    running = false;
    intents.head = intents.count = commands.head = commands.count = 0;
    current_link[0] = 0;
#ifdef __ANDROID__
    SDL_Semaphore *ready = input_ready;
    SDL_SetAtomicInt(&waiting, 0);
    input_ready = NULL;
#endif
    SDL_UnlockSpinlock(&lock);
#ifdef __ANDROID__
    if (ready) SDL_DestroySemaphore(ready);
#endif
}

#ifdef __ANDROID__
void moi_notify_input(void) {
    if (SDL_CompareAndSwapAtomicInt(&waiting, 1, 0)) SDL_SignalSemaphore(input_ready);
}

// Arm first, then check both queues. A racing producer either wakes
// the waiter or leaves a pending item visible before it sleeps.
bool moi_arm_wait(void) {
    if (!input_ready) return false;
    SDL_SetAtomicInt(&waiting, 1);
    return true;
}
void moi_finish_wait(int ms) {
    if (ms) SDL_WaitSemaphoreTimeout(input_ready, ms);
    SDL_SetAtomicInt(&waiting, 0);
}
#endif

void moi_queue_link(const char *uri) {
    if (!uri || !*uri || SDL_strlen(uri) > MOI_LINK_LENGTH) return;
    for (const unsigned char *p = (const unsigned char *)uri; *p; ++p)
        if (*p < 33 || *p > 126) return;
    SDL_LockSpinlock(&lock);
    // Cold intents can precede SDL_Init. Desktop links come from argv.
#ifdef __ANDROID__
    if (put(&intents, uri) && running) moi_notify_input();
#else
    put(&intents, uri);
#endif
    SDL_UnlockSpinlock(&lock);
}
const char *moi_link(void) { return current_link; }

// Notifications carry no Scheme values. Push outside the queue lock
// because SDL invokes event watches synchronously, including on Android.
void moi_wake(void) {
    if (wake_type) {
        SDL_Event event = {0};
        event.type = wake_type;
        event.user.data1 = &commands;
        SDL_PushEvent(&event);
    }
}

void moi_post_action(const char *format, int id) {
    char text[MOI_ACTION_SIZE];
    int length = SDL_snprintf(text, sizeof(text), format, id);
    if (length <= 0 || length >= (int)sizeof(text)) return;
    SDL_LockSpinlock(&lock);
    bool queued = running && put(&commands, text);
    bool wake = queued && commands.count == 1;
#ifdef __ANDROID__
    if (wake) moi_notify_input();
#endif
    SDL_UnlockSpinlock(&lock);
#ifndef __ANDROID__
    if (wake) moi_wake();
#endif
}

bool moi_events_wake(const SDL_Event *event) {
    return event->type == wake_type && event->user.data1 == &commands;
}

bool moi_events_pending(void) {
    SDL_LockSpinlock(&lock);
    bool pending = intents.count || commands.count;
    SDL_UnlockSpinlock(&lock);
    return pending;
}

int moi_events_next(char *action) {
    SDL_LockSpinlock(&lock);
    int code = take(&intents, current_link) ? 7 : take(&commands, action) ? 8 : 0;
    SDL_UnlockSpinlock(&lock);
    return code;
}
