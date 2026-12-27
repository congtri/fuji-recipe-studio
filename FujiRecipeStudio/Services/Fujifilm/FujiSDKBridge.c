#include "FujiSDKBridge.h"

#include <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Layout matches XSDK_DeviceInformation in XAPI.H (all members are 1-byte
// aligned, so #pragma pack(1) has no effect on this struct).
typedef struct {
    char strVendor[256];
    char strManufacturer[256];
    char strProduct[256];
    char strFirmware[256];
    char strDeviceType[256];
    char strSerialNo[256];
    char strFramework[256];
    unsigned char bDeviceId;
    char strDeviceName[32];
    char strYNo[32];
} FujiSDKDeviceInformationRaw;

typedef long (*Fn_Init)(void *);
typedef long (*Fn_Exit)(void);
typedef long (*Fn_Detect)(long, char *, char *, long *);
typedef long (*Fn_OpenEx)(char *, void **, long *, void *);
typedef long (*Fn_Close)(void *);
typedef long (*Fn_GetErrorNumber)(void *, long *, long *);
typedef long (*Fn_GetDeviceInfo)(void *, FujiSDKDeviceInformationRaw *);
typedef long (*Fn_GetDeviceInfoEx)(void *, FujiSDKDeviceInformationRaw *, long *, long *);
typedef long (*Fn_CapPriorityMode)(void *, long *, long *);
typedef long (*Fn_SetPriorityMode)(void *, long);
typedef long (*Fn_GetDynamicRange)(void *, long *);
typedef long (*Fn_GetWBMode)(void *, long *);
typedef long (*Fn_CapWBMode)(void *, long *, long *);
typedef long (*Fn_CapWBColorTemp)(void *, long *, long *);
typedef long (*Fn_SetWBColorTemp)(void *, long);
typedef long (*Fn_GetWBColorTemp)(void *, long *);
typedef long (*Fn_GetProp)(void *, long, long, ...);
typedef long (*Fn_GetCustomSettingParameter)(void *, long, char *, long *, long *);
typedef long (*Fn_SetCustomSettingParameter)(void *, long, char *, long *, long *);
typedef long (*Fn_GetBackupSettings)(void *, long *, unsigned char *);

#define FUJI_CUSTOM_SETTING_PARAMETER_COUNT 23
#define FUJI_CUSTOM_SETTING_RESULT_COUNT 64
typedef long (*Fn_GetMode)(void *, long *);
typedef long (*Fn_SetMode)(void *, long);
typedef long (*Fn_GetDriveMode)(void *, long *);
typedef long (*Fn_SetDriveMode)(void *, long);
typedef long (*Fn_SetDynamicRange)(void *, long);
typedef long (*Fn_SetWBMode)(void *, long);
typedef long (*Fn_SetProp)(void *, long, long, ...);

static CFBundleRef g_bundle = NULL;
static int g_loaded = 0;

static Fn_Init pInit = NULL;
static Fn_Exit pExit = NULL;
static Fn_Detect pDetect = NULL;
static Fn_OpenEx pOpenEx = NULL;
static Fn_Close pClose = NULL;
static Fn_GetErrorNumber pGetErrorNumber = NULL;
static Fn_GetDeviceInfo pGetDeviceInfo = NULL;
static Fn_GetDeviceInfoEx pGetDeviceInfoEx = NULL;
static Fn_CapPriorityMode pCapPriorityMode = NULL;
static Fn_SetPriorityMode pSetPriorityMode = NULL;
static Fn_GetDynamicRange pGetDynamicRange = NULL;
static Fn_GetWBMode pGetWBMode = NULL;
static Fn_CapWBMode pCapWBMode = NULL;
static Fn_CapWBColorTemp pCapWBColorTemp = NULL;
static Fn_SetWBColorTemp pSetWBColorTemp = NULL;
static Fn_GetWBColorTemp pGetWBColorTemp = NULL;
static Fn_GetProp pGetProp = NULL;
static Fn_GetCustomSettingParameter pGetCustomSettingParameter = NULL;
static Fn_SetCustomSettingParameter pSetCustomSettingParameter = NULL;
static Fn_GetBackupSettings pGetBackupSettings = NULL;
static Fn_GetMode pGetMode = NULL;
static Fn_SetMode pSetMode = NULL;
static Fn_GetDriveMode pGetDriveMode = NULL;
static Fn_SetDriveMode pSetDriveMode = NULL;
static Fn_SetDynamicRange pSetDynamicRange = NULL;
static Fn_SetWBMode pSetWBMode = NULL;
static Fn_SetProp pSetProp = NULL;

static void *resolve(const char *name) {
    if (!g_bundle) return NULL;
    CFStringRef symbol = CFStringCreateWithCString(kCFAllocatorDefault, name, kCFStringEncodingUTF8);
    if (!symbol) return NULL;
    void *pointer = CFBundleGetFunctionPointerForName(g_bundle, symbol);
    CFRelease(symbol);
    return pointer;
}

static void resetPointers(void) {
    pInit = NULL;
    pExit = NULL;
    pDetect = NULL;
    pOpenEx = NULL;
    pClose = NULL;
    pGetErrorNumber = NULL;
    pGetDeviceInfo = NULL;
    pGetDeviceInfoEx = NULL;
    pCapPriorityMode = NULL;
    pSetPriorityMode = NULL;
    pGetDynamicRange = NULL;
    pGetWBMode = NULL;
    pCapWBMode = NULL;
    pCapWBColorTemp = NULL;
    pSetWBColorTemp = NULL;
    pGetWBColorTemp = NULL;
    pGetProp = NULL;
    pGetCustomSettingParameter = NULL;
    pSetCustomSettingParameter = NULL;
    pGetBackupSettings = NULL;
    pGetMode = NULL;
    pSetMode = NULL;
    pGetDriveMode = NULL;
    pSetDriveMode = NULL;
    pSetDynamicRange = NULL;
    pSetWBMode = NULL;
    pSetProp = NULL;
}

static void copyCString(char *destination, const char *source, int bufferSize) {
    if (!destination || bufferSize <= 0) return;
    if (!source) {
        destination[0] = '\0';
        return;
    }
    snprintf(destination, (size_t)bufferSize, "%s", source);
}

int fuji_sdk_load(const char *xapi_bundle_path) {
    if (g_loaded) return 0;
    if (!xapi_bundle_path || xapi_bundle_path[0] == '\0') return -1;

    CFURLRef url = CFURLCreateFromFileSystemRepresentation(
        kCFAllocatorDefault,
        (const UInt8 *)xapi_bundle_path,
        (CFIndex)strlen(xapi_bundle_path),
        true
    );
    if (!url) return -1;

    CFBundleRef bundle = CFBundleCreate(kCFAllocatorDefault, url);
    CFRelease(url);
    if (!bundle) return -1;

    if (!CFBundleLoadExecutable(bundle)) {
        CFRelease(bundle);
        return -1;
    }

    g_bundle = bundle;

    pInit = (Fn_Init)resolve("XSDK_Init");
    pExit = (Fn_Exit)resolve("XSDK_Exit");
    pDetect = (Fn_Detect)resolve("XSDK_Detect");
    pOpenEx = (Fn_OpenEx)resolve("XSDK_OpenEx");
    pClose = (Fn_Close)resolve("XSDK_Close");
    pGetErrorNumber = (Fn_GetErrorNumber)resolve("XSDK_GetErrorNumber");
    pGetDeviceInfo = (Fn_GetDeviceInfo)resolve("XSDK_GetDeviceInfo");
    pGetDeviceInfoEx = (Fn_GetDeviceInfoEx)resolve("XSDK_GetDeviceInfoEx");
    pCapPriorityMode = (Fn_CapPriorityMode)resolve("XSDK_CapPriorityMode");
    pSetPriorityMode = (Fn_SetPriorityMode)resolve("XSDK_SetPriorityMode");
    pGetDynamicRange = (Fn_GetDynamicRange)resolve("XSDK_GetDynamicRange");
    pGetWBMode = (Fn_GetWBMode)resolve("XSDK_GetWBMode");
    pCapWBMode = (Fn_CapWBMode)resolve("XSDK_CapWBMode");
    pCapWBColorTemp = (Fn_CapWBColorTemp)resolve("XSDK_CapWBColorTemp");
    pSetWBColorTemp = (Fn_SetWBColorTemp)resolve("XSDK_SetWBColorTemp");
    pGetWBColorTemp = (Fn_GetWBColorTemp)resolve("XSDK_GetWBColorTemp");
    pGetProp = (Fn_GetProp)resolve("XSDK_GetProp");
    // Exported by XAPI.bundle but not declared in the public headers. Used
    // only as a read fallback in USB RAW CONV./BACKUP RESTORE mode.
    pGetCustomSettingParameter = (Fn_GetCustomSettingParameter)resolve("XSDK_GetCustomSettingParameter");
    pSetCustomSettingParameter = (Fn_SetCustomSettingParameter)resolve("XSDK_SetCustomSettingParameter");
    pGetBackupSettings = (Fn_GetBackupSettings)resolve("XSDK_GetBackupSettings");
    pGetMode = (Fn_GetMode)resolve("XSDK_GetMode");
    pSetMode = (Fn_SetMode)resolve("XSDK_SetMode");
    pGetDriveMode = (Fn_GetDriveMode)resolve("XSDK_GetDriveMode");
    pSetDriveMode = (Fn_SetDriveMode)resolve("XSDK_SetDriveMode");
    pSetDynamicRange = (Fn_SetDynamicRange)resolve("XSDK_SetDynamicRange");
    pSetWBMode = (Fn_SetWBMode)resolve("XSDK_SetWBMode");
    pSetProp = (Fn_SetProp)resolve("XSDK_SetProp");

    int complete = pInit && pExit && pDetect && pOpenEx && pClose && pGetErrorNumber &&
        pGetDeviceInfo && pGetDeviceInfoEx && pCapPriorityMode && pSetPriorityMode &&
        pGetDynamicRange && pGetWBMode && pGetProp &&
        pGetMode && pSetMode && pGetDriveMode && pSetDriveMode && pSetDynamicRange &&
        pSetWBMode && pSetProp;

    if (!complete) {
        resetPointers();
        if (CFBundleIsExecutableLoaded(bundle)) CFBundleUnloadExecutable(bundle);
        CFRelease(bundle);
        g_bundle = NULL;
        return -1;
    }

    g_loaded = 1;
    return 0;
}

void fuji_sdk_unload(void) {
    resetPointers();
    if (g_bundle) {
        if (CFBundleIsExecutableLoaded(g_bundle)) CFBundleUnloadExecutable(g_bundle);
        CFRelease(g_bundle);
        g_bundle = NULL;
    }
    g_loaded = 0;
}

int fuji_sdk_is_loaded(void) {
    return g_loaded;
}

int fuji_sdk_init(void) {
    if (!g_loaded || !pInit) return -1;
    // On macOS XSDK_Init expects NULL for hLib (see SDK Programming Reference
    // section 4.1.1.1).
    return (int)pInit(NULL);
}

int fuji_sdk_exit(void) {
    if (!g_loaded || !pExit) return -1;
    return (int)pExit();
}

int fuji_sdk_detect_usb(long *out_count) {
    if (!g_loaded || !pDetect || !out_count) return -1;
    *out_count = 0;
    return (int)pDetect(0x00000001L /* XSDK_DSC_IF_USB */, NULL, NULL, out_count);
}

int fuji_sdk_open_enum(long index, void **out_handle, long *out_camera_mode) {
    if (!g_loaded || !pOpenEx || !out_handle) return -1;
    char device[32];
    snprintf(device, sizeof(device), "ENUM:%ld", index);
    void *handle = NULL;
    long mode = 0;
    long result = pOpenEx(device, &handle, &mode, NULL);
    if (result != 0) return (int)result;
    *out_handle = handle;
    if (out_camera_mode) *out_camera_mode = mode;
    return 0;
}

int fuji_sdk_close(void *handle) {
    if (!g_loaded || !pClose) return -1;
    return (int)pClose(handle);
}

int fuji_sdk_get_error_number(void *handle, long *out_api_code, long *out_error_code) {
    if (!g_loaded || !pGetErrorNumber) return -1;
    long api = 0;
    long error = 0;
    long result = pGetErrorNumber(handle, &api, &error);
    if (out_api_code) *out_api_code = api;
    if (out_error_code) *out_error_code = error;
    return (int)result;
}

int fuji_sdk_get_device_info(
    void *handle,
    char *out_product,
    char *out_firmware,
    char *out_serial_number,
    char *out_interface_type,
    int buffer_size
) {
    if (!g_loaded || !pGetDeviceInfo) return -1;
    FujiSDKDeviceInformationRaw info;
    memset(&info, 0, sizeof(info));
    long result = pGetDeviceInfo(handle, &info);
    if (result != 0) return (int)result;
    copyCString(out_product, info.strProduct, buffer_size);
    copyCString(out_firmware, info.strFirmware, buffer_size);
    copyCString(out_serial_number, info.strSerialNo, buffer_size);
    copyCString(out_interface_type, info.strFramework, buffer_size);
    return 0;
}

int fuji_sdk_get_supported_api_codes(void *handle, long *out_codes, long capacity, long *out_count) {
    if (!g_loaded || !pGetDeviceInfoEx || !out_count) return -1;
    FujiSDKDeviceInformationRaw info;
    memset(&info, 0, sizeof(info));
    long count = 0;
    long result = pGetDeviceInfoEx(handle, &info, &count, NULL);
    if (result != 0) return (int)result;
    if (count < 0) count = 0;
    *out_count = count;
    if (!out_codes || capacity < count || count == 0) return 0;

    long *buffer = (long *)malloc(sizeof(long) * (size_t)count);
    if (!buffer) return -1;
    long requested = count;
    result = pGetDeviceInfoEx(handle, &info, &requested, buffer);
    if (result == 0) {
        long copied = requested < count ? requested : count;
        memcpy(out_codes, buffer, sizeof(long) * (size_t)copied);
        *out_count = copied;
    }
    free(buffer);
    return (int)result;
}

int fuji_sdk_cap_priority_mode(void *handle, long *out_modes, long capacity, long *out_count) {
    if (!g_loaded || !pCapPriorityMode || !out_count) return -1;
    long count = 0;
    long result = pCapPriorityMode(handle, &count, NULL);
    if (result != 0) return (int)result;
    if (count < 0) count = 0;
    *out_count = count;
    if (!out_modes || capacity < count || count == 0) return 0;

    long *buffer = (long *)malloc(sizeof(long) * (size_t)count);
    if (!buffer) return -1;
    long requested = count;
    result = pCapPriorityMode(handle, &requested, buffer);
    if (result == 0) {
        long copied = requested < count ? requested : count;
        memcpy(out_modes, buffer, sizeof(long) * (size_t)copied);
        *out_count = copied;
    }
    free(buffer);
    return (int)result;
}

int fuji_sdk_set_priority_mode(void *handle, long mode) {
    if (!g_loaded || !pSetPriorityMode) return -1;
    return (int)pSetPriorityMode(handle, mode);
}

int fuji_sdk_get_dynamic_range(void *handle, long *out_value) {
    if (!g_loaded || !pGetDynamicRange || !out_value) return -1;
    long value = 0;
    long result = pGetDynamicRange(handle, &value);
    if (result == 0) *out_value = value;
    return (int)result;
}

int fuji_sdk_get_wb_mode(void *handle, long *out_value) {
    if (!g_loaded || !pGetWBMode || !out_value) return -1;
    long value = 0;
    long result = pGetWBMode(handle, &value);
    if (result == 0) *out_value = value;
    return (int)result;
}


static int copyLongList(
    long *out_values,
    long capacity,
    long *out_count,
    const long *values,
    long count
) {
    if (count < 0) count = 0;
    *out_count = count;
    if (!out_values || capacity < count || count == 0) return 0;
    long copied = count < capacity ? count : capacity;
    memcpy(out_values, values, sizeof(long) * (size_t)copied);
    *out_count = copied;
    return 0;
}

int fuji_sdk_has_wb_color_temp(void) {
    return (g_loaded && pCapWBMode && pCapWBColorTemp && pSetWBColorTemp && pGetWBColorTemp) ? 1 : 0;
}

int fuji_sdk_cap_wb_mode(void *handle, long *out_modes, long capacity, long *out_count) {
    if (!g_loaded || !pCapWBMode || !out_count) return -1;
    long count = 0;
    long result = pCapWBMode(handle, &count, NULL);
    if (result != 0) return (int)result;
    if (count < 0) count = 0;
    if (count == 0) {
        *out_count = 0;
        return 0;
    }
    long *buffer = (long *)malloc(sizeof(long) * (size_t)count);
    if (!buffer) return -1;
    long requested = count;
    result = pCapWBMode(handle, &requested, buffer);
    if (result == 0) {
        copyLongList(out_modes, capacity, out_count, buffer, requested);
    }
    free(buffer);
    return (int)result;
}

int fuji_sdk_cap_wb_color_temp(void *handle, long *out_values, long capacity, long *out_count) {
    if (!g_loaded || !pCapWBColorTemp || !out_count) return -1;
    long count = 0;
    long result = pCapWBColorTemp(handle, &count, NULL);
    if (result != 0) return (int)result;
    if (count < 0) count = 0;
    if (count == 0) {
        *out_count = 0;
        return 0;
    }
    long *buffer = (long *)malloc(sizeof(long) * (size_t)count);
    if (!buffer) return -1;
    long requested = count;
    result = pCapWBColorTemp(handle, &requested, buffer);
    if (result == 0) {
        copyLongList(out_values, capacity, out_count, buffer, requested);
    }
    free(buffer);
    return (int)result;
}

int fuji_sdk_set_wb_color_temp(void *handle, long kelvin) {
    if (!g_loaded || !pSetWBColorTemp) return -1;
    return (int)pSetWBColorTemp(handle, kelvin);
}

int fuji_sdk_get_wb_color_temp(void *handle, long *out_value) {
    if (!g_loaded || !pGetWBColorTemp || !out_value) return -1;
    long value = 0;
    long result = pGetWBColorTemp(handle, &value);
    if (result == 0) *out_value = value;
    return (int)result;
}

int fuji_sdk_has_custom_setting_parameter(void) {
    return (g_loaded && pGetCustomSettingParameter) ? 1 : 0;
}

int fuji_sdk_get_custom_setting_parameter(
    void *handle,
    long slot,
    char *out_name,
    int name_buffer_size,
    long *out_values,
    long *out_errors,
    int count
) {
    if (!g_loaded || !pGetCustomSettingParameter || !out_values || !out_errors || count <= 0) return -1;
    if (slot < 1 || slot > 7) return -1;

    char name[256];
    memset(name, 0, sizeof(name));
    long values[FUJI_CUSTOM_SETTING_PARAMETER_COUNT];
    long errors[FUJI_CUSTOM_SETTING_PARAMETER_COUNT];
    memset(values, 0, sizeof(values));
    memset(errors, 0, sizeof(errors));

    long result = pGetCustomSettingParameter(handle, slot, name, values, errors);
    if (result != 0) return (int)result;

    if (out_name && name_buffer_size > 0) {
        snprintf(out_name, (size_t)name_buffer_size, "%s", name);
    }
    int copied = count < FUJI_CUSTOM_SETTING_PARAMETER_COUNT ? count : FUJI_CUSTOM_SETTING_PARAMETER_COUNT;
    for (int i = 0; i < copied; i++) {
        out_values[i] = values[i];
        out_errors[i] = errors[i];
    }
    for (int i = copied; i < count; i++) {
        out_values[i] = 0;
        out_errors[i] = -1;
    }
    return 0;
}

int fuji_sdk_has_set_custom_setting_parameter(void) {
    return (g_loaded && pSetCustomSettingParameter) ? 1 : 0;
}

int fuji_sdk_set_custom_setting_parameter(
    void *handle,
    long slot,
    const char *name,
    const long *values,
    long *out_results,
    int count
) {
    if (!g_loaded || !pSetCustomSettingParameter || !name || !values || !out_results || count <= 0) return -1;
    if (slot < 1 || slot > 7) return -1;

    char name_buffer[256];
    snprintf(name_buffer, sizeof(name_buffer), "%s", name);
    long results[FUJI_CUSTOM_SETTING_RESULT_COUNT];
    memset(results, 0, sizeof(results));

    long result = pSetCustomSettingParameter(handle, slot, name_buffer, (long *)values, results);
    if (result != 0) return (int)result;

    int copied = count < FUJI_CUSTOM_SETTING_RESULT_COUNT ? count : FUJI_CUSTOM_SETTING_RESULT_COUNT;
    for (int i = 0; i < copied; i++) out_results[i] = results[i];
    for (int i = copied; i < count; i++) out_results[i] = -1;
    return 0;
}

int fuji_sdk_has_backup_settings(void) {
    return (g_loaded && pGetBackupSettings) ? 1 : 0;
}

int fuji_sdk_get_backup_settings(void *handle, unsigned char *out_buffer, long capacity, long *out_size) {
    if (!g_loaded || !pGetBackupSettings || !out_size) return -1;

    long size = 0;
    long result = pGetBackupSettings(handle, &size, NULL);
    if (result != 0) return (int)result;
    *out_size = size;
    if (!out_buffer) return 0;
    if (size <= 0 || capacity < size) return -1;

    long requested = size;
    result = pGetBackupSettings(handle, &requested, out_buffer);
    if (result == 0) *out_size = requested;
    return (int)result;
}

int fuji_sdk_get_prop1(void *handle, long api_code, long api_param, long *out_value) {
    if (!g_loaded || !pGetProp || !out_value) return -1;
    long value = 0;
    long result = pGetProp(handle, api_code, api_param, &value);
    if (result == 0) *out_value = value;
    return (int)result;
}

int fuji_sdk_get_prop2(void *handle, long api_code, long api_param, long *out_value1, long *out_value2) {
    if (!g_loaded || !pGetProp || !out_value1 || !out_value2) return -1;
    long value1 = 0;
    long value2 = 0;
    long result = pGetProp(handle, api_code, api_param, &value1, &value2);
    if (result == 0) {
        *out_value1 = value1;
        *out_value2 = value2;
    }
    return (int)result;
}

int fuji_sdk_get_white_balance_tune(void *handle, long wb_mode, long *out_r, long *out_b) {
    if (!g_loaded || !pGetProp || !out_r || !out_b) return -1;
    long r = 0;
    long b = 0;
    long result = pGetProp(handle, 0x2305L, 3L, wb_mode, &r, &b);
    if (result == 0) {
        *out_r = r;
        *out_b = b;
    }
    return (int)result;
}

int fuji_sdk_get_mode(void *handle, long *out_mode) {
    if (!g_loaded || !pGetMode || !out_mode) return -1;
    long mode = 0;
    long result = pGetMode(handle, &mode);
    if (result == 0) *out_mode = mode;
    return (int)result;
}

int fuji_sdk_set_mode(void *handle, long mode) {
    if (!g_loaded || !pSetMode) return -1;
    return (int)pSetMode(handle, mode);
}

int fuji_sdk_get_drive_mode(void *handle, long *out_mode) {
    if (!g_loaded || !pGetDriveMode || !out_mode) return -1;
    long mode = 0;
    long result = pGetDriveMode(handle, &mode);
    if (result == 0) *out_mode = mode;
    return (int)result;
}

int fuji_sdk_set_drive_mode(void *handle, long mode) {
    if (!g_loaded || !pSetDriveMode) return -1;
    return (int)pSetDriveMode(handle, mode);
}

int fuji_sdk_set_dynamic_range(void *handle, long value) {
    if (!g_loaded || !pSetDynamicRange) return -1;
    return (int)pSetDynamicRange(handle, value);
}

int fuji_sdk_set_wb_mode(void *handle, long value) {
    if (!g_loaded || !pSetWBMode) return -1;
    return (int)pSetWBMode(handle, value);
}

int fuji_sdk_set_prop1(void *handle, long api_code, long api_param, long value) {
    if (!g_loaded || !pSetProp) return -1;
    return (int)pSetProp(handle, api_code, api_param, value);
}

int fuji_sdk_set_prop2(void *handle, long api_code, long api_param, long value1, long value2) {
    if (!g_loaded || !pSetProp) return -1;
    return (int)pSetProp(handle, api_code, api_param, value1, value2);
}

int fuji_sdk_set_prop3(void *handle, long api_code, long api_param, long value1, long value2, long value3) {
    if (!g_loaded || !pSetProp) return -1;
    return (int)pSetProp(handle, api_code, api_param, value1, value2, value3);
}
