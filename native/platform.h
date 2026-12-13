#pragma once

void moi_haptic(void);
int moi_ui_reduced(void);
int moi_power(void);
int moi_sensor_open(void);
double moi_sensor_axis(int axis);
int moi_gyro_open(void);
double moi_gyro_axis(int axis);
void moi_sensor_close(void);
int moi_request_permission(const char *name);
int moi_permission_result(void);
