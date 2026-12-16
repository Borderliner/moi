#pragma once

void moi_haptic(void);
int moi_ui_reduced(void);
enum MoiPreference { MOI_APPEARANCE, MOI_REDUCE_MOTION, MOI_HIGH_CONTRAST,
                     MOI_REDUCE_TRANSPARENCY, MOI_TEXT_SCALE };
double moi_platform_preference(int kind);
double moi_system_preference(int kind);
const char *moi_preferred_locales(void);
int moi_open_url(const char *url);
int moi_power(void);
int moi_sensor_open(void);
double moi_sensor_axis(int axis);
int moi_gyro_open(void);
double moi_gyro_axis(int axis);
void moi_sensor_close(void);
int moi_request_permission(const char *name);
int moi_permission_result(void);
