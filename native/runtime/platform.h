#pragma once

int moi_put_html(const char *plain, const char *html);
char *moi_read_html(void);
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
// A status check never prompts. Requests return 1 for asynchronous
// completion via moi_permission_result, 0 for unavailable and -1 for busy.
enum MoiPermission { MOI_UNAVAILABLE, MOI_GRANTED, MOI_DENIED, MOI_PROMPT, MOI_BUSY };
int moi_camera_permission_status(void);
int moi_request_camera_permission(void);
#ifdef __ANDROID__
int moi_claim_camera_prompt(void);
void moi_finish_camera_prompt(void);
#endif
int moi_request_permission(const char *name);
int moi_permission_result(void);
