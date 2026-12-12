#include <SDL3/SDL.h>
#include "platform.h"

static SDL_Sensor *accelerometer;
static bool sensor_init_failed;
static float axes[3];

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
