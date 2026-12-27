#ifndef FUJI_SDK_BRIDGE_H
#define FUJI_SDK_BRIDGE_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Thin C shim over the Fujifilm X/GFX Camera SDK (XAPI.bundle).
///
/// The SDK is loaded at runtime with CFBundle so the app does not link against
/// Fujifilm's binaries at build time. All functions return 0 on success and -1
/// on error unless noted otherwise. Use `fuji_sdk_get_error_number` to read the
/// SDK error state after a failed call.

int fuji_sdk_load(const char *xapi_bundle_path);
void fuji_sdk_unload(void);
int fuji_sdk_is_loaded(void);

int fuji_sdk_init(void);
int fuji_sdk_exit(void);
int fuji_sdk_detect_usb(long *out_count);
int fuji_sdk_open_enum(long index, void **out_handle, long *out_camera_mode);
int fuji_sdk_close(void *handle);
int fuji_sdk_get_error_number(void *handle, long *out_api_code, long *out_error_code);

/// Copies the device information into caller-provided buffers of `buffer_size`
/// bytes each (256 is recommended). Returns 0 on success.
int fuji_sdk_get_device_info(
    void *handle,
    char *out_product,
    char *out_firmware,
    char *out_serial_number,
    char *out_interface_type,
    int buffer_size
);

/// Copies supported API codes into `out_codes` (when non-NULL and capacity is
/// large enough) and always writes the total count to `out_count`.
int fuji_sdk_get_supported_api_codes(void *handle, long *out_codes, long capacity, long *out_count);

int fuji_sdk_cap_priority_mode(void *handle, long *out_modes, long capacity, long *out_count);
int fuji_sdk_set_priority_mode(void *handle, long mode);

int fuji_sdk_get_mode(void *handle, long *out_mode);
int fuji_sdk_set_mode(void *handle, long mode);
int fuji_sdk_get_drive_mode(void *handle, long *out_mode);
int fuji_sdk_set_drive_mode(void *handle, long mode);

int fuji_sdk_set_dynamic_range(void *handle, long value);
int fuji_sdk_set_wb_mode(void *handle, long value);

/// Model-dependent parameter setters (XSDK_SetProp with 1, 2 or 3 values).
int fuji_sdk_set_prop1(void *handle, long api_code, long api_param, long value);
int fuji_sdk_set_prop2(void *handle, long api_code, long api_param, long value1, long value2);
int fuji_sdk_set_prop3(void *handle, long api_code, long api_param, long value1, long value2, long value3);

#ifdef __cplusplus
}
#endif

#endif /* FUJI_SDK_BRIDGE_H */
