#include <SDL3/SDL.h>
#include "platform/platform.h"

static SDL_Sensor *accelerometer, *gyroscope;
static bool sensor_init_failed;
static float axes[3], rotation[3];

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
