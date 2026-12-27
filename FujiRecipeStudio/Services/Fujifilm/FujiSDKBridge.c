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
    pGetMode = (Fn_GetMode)resolve("XSDK_GetMode");
    pSetMode = (Fn_SetMode)resolve("XSDK_SetMode");
    pGetDriveMode = (Fn_GetDriveMode)resolve("XSDK_GetDriveMode");
    pSetDriveMode = (Fn_SetDriveMode)resolve("XSDK_SetDriveMode");
    pSetDynamicRange = (Fn_SetDynamicRange)resolve("XSDK_SetDynamicRange");
    pSetWBMode = (Fn_SetWBMode)resolve("XSDK_SetWBMode");
    pSetProp = (Fn_SetProp)resolve("XSDK_SetProp");

    int complete = pInit && pExit && pDetect && pOpenEx && pClose && pGetErrorNumber &&
        pGetDeviceInfo && pGetDeviceInfoEx && pCapPriorityMode && pSetPriorityMode &&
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
