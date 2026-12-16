#include "platform/platform.h"
#include <windows.h>

static double setting(const wchar_t *path, const wchar_t *name, double missing) {
    DWORD value, size = sizeof(value);
    if (RegGetValueW(HKEY_CURRENT_USER, path, name, RRF_RT_REG_DWORD, NULL, &value, &size) != ERROR_SUCCESS)
        return missing;
    return value;
}

double moi_platform_preference(int kind) {
    const wchar_t *theme = L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize";
    switch (kind) {
    case MOI_APPEARANCE: {
        double light = setting(theme, L"AppsUseLightTheme", -1);
        return light < 0 ? 0 : light ? 1 : 2;
    }
    case MOI_HIGH_CONTRAST: {
        HIGHCONTRASTW contrast = {sizeof(contrast)};
        return SystemParametersInfoW(SPI_GETHIGHCONTRAST, sizeof(contrast), &contrast, 0)
            && (contrast.dwFlags & HCF_HIGHCONTRASTON);
    }
    case MOI_REDUCE_TRANSPARENCY: return !setting(theme, L"EnableTransparency", 1);
    case MOI_TEXT_SCALE: return setting(L"Software\\Microsoft\\Accessibility", L"TextScaleFactor", 100) / 100;
    default: return 0;
    }
}

int moi_ui_reduced(void) {
    BOOL enabled = TRUE;
    return SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION, 0, &enabled, 0) && !enabled;
}

void moi_haptic(void) {}
int moi_request_permission(const char *name) {
    (void)name;
    return 0;
}

int moi_permission_result(void) { return 0; }
