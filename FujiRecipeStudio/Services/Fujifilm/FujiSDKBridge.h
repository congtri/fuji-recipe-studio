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

int fuji_sdk_get_dynamic_range(void *handle, long *out_value);
int fuji_sdk_get_wb_mode(void *handle, long *out_value);

/// White Balance Color Temperature (XAPI.H sections 4.1.10.4–4.1.10.6).
/// All functions return 0 on success and -1 on error or when the loaded SDK
/// does not export the corresponding documented symbol.
int fuji_sdk_has_wb_color_temp(void);
int fuji_sdk_cap_wb_mode(void *handle, long *out_modes, long capacity, long *out_count);
int fuji_sdk_cap_wb_color_temp(void *handle, long *out_values, long capacity, long *out_count);
int fuji_sdk_set_wb_color_temp(void *handle, long kelvin);
int fuji_sdk_get_wb_color_temp(void *handle, long *out_value);

/// Model-dependent getters (`XSDK_GetProp`). `get_prop1` reads one output,
/// `get_prop2` reads two outputs (for example Monochromatic Color), and
/// `get_white_balance_tune` takes the WB mode code and returns the R/B shift.
int fuji_sdk_get_prop1(void *handle, long api_code, long api_param, long *out_value);
int fuji_sdk_get_prop2(void *handle, long api_code, long api_param, long *out_value1, long *out_value2);
int fuji_sdk_get_white_balance_tune(void *handle, long wb_mode, long *out_r, long *out_b);

/// Read-only access to one stored custom slot (C1–C7) through the SDK's
/// `XSDK_GetCustomSettingParameter`, available in USB RAW CONV./BACKUP RESTORE
/// mode. `out_values` / `out_errors` hold 23 entries for property codes
/// 0xD18E...0xD1A4 (0xD1A4 - 0xD18E + 1). A non-zero error entry means that
/// property is not available on this camera body; its value must be ignored.
/// Returns 0 on success.
int fuji_sdk_has_custom_setting_parameter(void);
int fuji_sdk_has_set_custom_setting_parameter(void);
int fuji_sdk_get_custom_setting_parameter(
    void *handle,
    long slot,
    char *out_name,
    int name_buffer_size,
    long *out_values,
    long *out_errors,
    int count
);

/// Writes one stored custom slot (C1–C7) through the SDK's
/// `XSDK_SetCustomSettingParameter`. `name` is the slot name, `values` holds
/// 23 entries for property codes 0xD18E...0xD1A4 (0 for unsupported fields).
/// `out_results` receives per-property status codes (pass at least 64 longs).
/// Returns 0 when the SDK call completed; inspect `out_results` and read back
/// the slot to verify which properties were accepted.
int fuji_sdk_set_custom_setting_parameter(
    void *handle,
    long slot,
    const char *name,
    const long *values,
    long *out_results,
    int count
);

/// Read-only download of the camera's complete settings backup
/// (`XSDK_GetBackupSettings`). Pass `out_buffer == NULL` to query the size in
/// `out_size`, then call again with a buffer of at least that capacity.
/// Callers should retry on busy error codes via `fuji_sdk_get_error_number`.
int fuji_sdk_has_backup_settings(void);
int fuji_sdk_get_backup_settings(void *handle, unsigned char *out_buffer, long capacity, long *out_size);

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
