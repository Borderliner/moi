#include <SDL3/SDL.h>
#include "platform/platform.h"

#if !defined(MOI_CAMERA) || (!defined(__ANDROID__) && !defined(__APPLE__))
// Platforms without a separate prompt enforce policy on device open.
int moi_camera_permission_status(void) { return MOI_UNAVAILABLE; }
int moi_request_camera_permission(void) { return 0; }
#endif

static SDL_Sensor *accelerometer, *gyroscope;
static bool sensor_init_failed;
static float axes[3], rotation[3];

double moi_system_preference(int kind) {
    if (kind == MOI_REDUCE_MOTION) return moi_ui_reduced();
    double value = moi_platform_preference(kind);
    if (kind == MOI_APPEARANCE && !value) {
        switch (SDL_GetSystemTheme()) {
        case SDL_SYSTEM_THEME_LIGHT: return 1;
        case SDL_SYSTEM_THEME_DARK: return 2;
        default: return 0;
        }
    }
    return kind == MOI_TEXT_SCALE && !(value > 0) ? 1 : value;
}

// SDL owns the strings in one allocation. Copy complete tags in preference
// order before releasing it. Scheme copies the result on the app thread.
const char *moi_preferred_locales(void) {
    static char tags[2048];
    int count = 0;
    SDL_Locale **locales = SDL_GetPreferredLocales(&count);
    size_t used = 0;
    for (int i = 0; locales && i < count; ++i) {
        const char *lang = locales[i]->language;
        const char *country = locales[i]->country;
        if (!lang || !*lang) continue;
        size_t length = SDL_strlen(lang) + (country && *country ? SDL_strlen(country) + 1 : 0);
        if (length + 1 >= sizeof(tags) - used) break;
        if (used) tags[used++] = ',';
        used += SDL_snprintf(tags + used, sizeof(tags) - used, "%s%s%s", lang,
                             country && *country ? "-" : "", country ? country : "");
    }
    tags[used] = 0;
    SDL_free(locales);
    return tags;
}

int moi_open_url(const char *url) {
    return SDL_OpenURL(url);
}

int moi_power(void) {
    int percent = -1;
    SDL_GetPowerInfo(NULL, &percent);
    return percent;
}

static int open_sensor(SDL_Sensor **sensor, SDL_SensorType type) {
    if (*sensor) return 1;
    if (sensor_init_failed) return 0;
    if (!SDL_WasInit(SDL_INIT_SENSOR) && !SDL_InitSubSystem(SDL_INIT_SENSOR)) {
        SDL_Log("Sensors: %s", SDL_GetError());
        sensor_init_failed = true;
        return 0;
    }
    int count = 0;
    SDL_SensorID *ids = SDL_GetSensors(&count);
    for (int i = 0; i < count && !*sensor; i++) {
        if (SDL_GetSensorTypeForID(ids[i]) == type)
            *sensor = SDL_OpenSensor(ids[i]);
    }
    SDL_free(ids);
    return *sensor != NULL;
}

static double sample(SDL_Sensor *sensor, float *values, int axis) {
    if (axis < 0 || axis >= 3 || !sensor) return 0;
    // The Scheme sampler reads X, Y, Z in order from a single snapshot.
    if (!axis && !SDL_GetSensorData(sensor, values, 3)) SDL_memset(values, 0, sizeof(float) * 3);
    return values[axis];
}

int moi_sensor_open(void) { return open_sensor(&accelerometer, SDL_SENSOR_ACCEL); }
int moi_gyro_open(void) { return open_sensor(&gyroscope, SDL_SENSOR_GYRO); }
double moi_sensor_axis(int axis) { return sample(accelerometer, axes, axis); }
double moi_gyro_axis(int axis) { return sample(gyroscope, rotation, axis); }

void moi_sensor_close(void) {
    if (accelerometer) SDL_CloseSensor(accelerometer);
    if (gyroscope) SDL_CloseSensor(gyroscope);
    accelerometer = gyroscope = NULL;
    sensor_init_failed = false;
}
