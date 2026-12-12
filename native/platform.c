#include <SDL3/SDL.h>
#include "platform.h"

static SDL_Sensor *accelerometer;
static bool sensor_init_failed;
static float axes[3];
static SDL_AtomicInt permission;

int moi_power(void) {
    int percent = -1;
    SDL_GetPowerInfo(NULL, &percent);
    return percent;
}

int moi_sensor_open(void) {
    if (accelerometer) return 1;
    if (sensor_init_failed) return 0;
    if (!SDL_WasInit(SDL_INIT_SENSOR) && !SDL_InitSubSystem(SDL_INIT_SENSOR)) {
        SDL_Log("Sensors: %s", SDL_GetError());
        sensor_init_failed = true;
        return 0;
    }
    int count = 0;
    SDL_SensorID *ids = SDL_GetSensors(&count);
    for (int i = 0; i < count && !accelerometer; i++) {
        if (SDL_GetSensorTypeForID(ids[i]) == SDL_SENSOR_ACCEL)
            accelerometer = SDL_OpenSensor(ids[i]);
    }
    SDL_free(ids);
    return accelerometer != NULL;
}

double moi_sensor_axis(int axis) {
    if (axis < 0 || axis >= 3 || !accelerometer) return 0;
    // The Scheme sampler reads X, Y, Z in order from a single snapshot.
    if (!axis && !SDL_GetSensorData(accelerometer, axes, 3)) SDL_zeroa(axes);
    return axes[axis];
}

void moi_sensor_close(void) {
    if (accelerometer) SDL_CloseSensor(accelerometer);
    accelerometer = NULL;
    sensor_init_failed = false;
}

#ifdef __ANDROID__
#include <jni.h>

void moi_haptic(void) {
    JNIEnv *env = (JNIEnv *)SDL_GetAndroidJNIEnv();
    if (!env) return;
    jobject activity = (jobject)SDL_GetAndroidActivity();
    if (!activity) return;
    jclass cls = (*env)->GetObjectClass(env, activity);
    jmethodID tap = cls ? (*env)->GetMethodID(env, cls, "tapFeedback", "()V") : NULL;
    if (tap) (*env)->CallVoidMethod(env, activity, tap);
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        SDL_LogWarn(SDL_LOG_CATEGORY_APPLICATION, "moi: haptics unavailable");
    }
    if (cls) (*env)->DeleteLocalRef(env, cls);
    (*env)->DeleteLocalRef(env, activity);
}

// No callback crosses into Scheme. One outstanding request, including the
// window between receiving a result and consuming it on the SDL thread.
static void SDLCALL answered(void *data, const char *name, bool granted) {
    (void)data;
    (void)name;
    SDL_SetAtomicInt(&permission, granted ? 2 : 3);
}

int moi_request_permission(const char *name) {
    if (!SDL_CompareAndSwapAtomicInt(&permission, 0, 1)) return 0;
    if (SDL_RequestAndroidPermission(name, answered, NULL)) return 1;
    SDL_SetAtomicInt(&permission, 0);
    return 0;
}
#else
void moi_haptic(void) {}
int moi_request_permission(const char *name) {
    (void)name;
    return 0;
}
#endif

int moi_permission_result(void) {
    int result = SDL_GetAtomicInt(&permission);
    if (result < 2) return 0;
    SDL_SetAtomicInt(&permission, 0);
    return result == 2 ? 1 : -1;
}
