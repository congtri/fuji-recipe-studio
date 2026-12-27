import Foundation

// MARK: - Model types

struct FujifilmDeviceInfo: Equatable, Sendable {
    let product: String
    let firmware: String
    let serialNumber: String
    let interfaceType: String
}

struct FujifilmDetectedCamera: Equatable, Sendable {
    let index: Int
}

/// One stored custom slot returned by `XSDK_GetCustomSettingParameter`
/// (available in USB RAW CONV./BACKUP RESTORE mode).
struct FujifilmCustomSetting: Equatable, Sendable {
    /// Name stored in the camera's custom setting bank (may be empty).
    let name: String
    /// Values for property codes 0xD18E...0xD1A4. `nil` means the camera
    /// rejected that property for this slot.
    let values: [Int?]
}

enum FujifilmSDKError: Error, Equatable, Sendable {
    case libraryUnavailable
    case notInitialized
    case callFailed(operation: String, apiCode: Int, errorCode: Int)
    case connectionLost(operation: String)

    var isUnsupported: Bool {
        guard case .callFailed(_, _, let code) = self else { return false }
        return code == FujifilmSDKErrorCode.unsupported || code == FujifilmSDKErrorCode.apiNotFound
    }

    var isConnectionLost: Bool {
        switch self {
        case .connectionLost:
            return true
        case .callFailed(_, _, let code):
            return code == FujifilmSDKErrorCode.communication || code == FujifilmSDKErrorCode.timeout
        default:
            return false
        }
    }

    var isTransientBusy: Bool {
        guard case .callFailed(_, _, let code) = self else { return false }
        return code == FujifilmSDKErrorCode.busy || code == FujifilmSDKErrorCode.runningOtherFunction
    }

    /// Optional read getters (for example Clarity on an older camera) may be
    /// rejected without invalidating the rest of a camera slot.
    var isOptionalReadUnsupported: Bool {
        guard case .callFailed(_, _, let code) = self else { return false }
        return code == FujifilmSDKErrorCode.unsupported
            || code == FujifilmSDKErrorCode.apiNotFound
            || code == FujifilmSDKErrorCode.parameter
            || code == FujifilmSDKErrorCode.apiMismatch
    }
}

extension FujifilmSDKError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .libraryUnavailable:
            return L("connection.sdkLoadFailed")
        case .notInitialized:
            return L("connection.sdkNotInitialized")
        case .connectionLost:
            return L("error.cameraDisconnected")
        case .callFailed(let operation, let apiCode, let errorCode):
            return LF(
                "error.cameraSDK",
                operation,
                UInt32(truncatingIfNeeded: apiCode),
                UInt32(truncatingIfNeeded: errorCode)
            )
        }
    }
}

// MARK: - Backend abstractions (injectable for tests)

/// Owns the process-wide SDK lifecycle and enumerates/opens cameras.
protocol FujifilmSDKBackend: Sendable {
    func initialize() async throws
    func shutdown() async
    func detectCameras() async throws -> [FujifilmDetectedCamera]
    func openCamera(_ camera: FujifilmDetectedCamera) async throws -> any FujifilmCameraSession
}

/// One open camera session.
protocol FujifilmCameraSession: Sendable {
    func deviceInfo() async throws -> FujifilmDeviceInfo
    func supportedAPICodes() async throws -> Set<Int>

    func priorityModes() async throws -> [Int]
    func setPriorityMode(_ mode: Int) async throws

    func currentMode() async throws -> Int
    func setMode(_ mode: Int) async throws
    func driveMode() async throws -> Int
    func setDriveMode(_ mode: Int) async throws

    func setDynamicRange(_ value: Int) async throws
    func setWBMode(_ value: Int) async throws
    func setColorTemperature(_ kelvin: Int) async throws
    func setProp(operation: String, apiCode: Int, param: Int, values: [Int]) async throws
    func close() async

    // Read-only getters used to inspect the camera's C1–C7 custom slots and
    // verify White Balance transfers.
    func dynamicRange() async throws -> Int
    func wbMode() async throws -> Int
    func whiteBalanceModes() async throws -> [Int]
    func whiteBalanceColorTemperatures() async throws -> [Int]
    func colorTemperature() async throws -> Int
    func readPropValue(operation: String, apiCode: Int, param: Int) async throws -> Int
    func readPropPair(operation: String, apiCode: Int, param: Int) async throws -> (Int, Int)
    func whiteBalanceTune(wbMode: Int) async throws -> (r: Int, b: Int)

    /// Reads one stored custom slot with `XSDK_GetCustomSettingParameter`.
    /// Works in USB RAW CONV./BACKUP RESTORE mode, where the camera does not
    /// allow switching modes. `slot` is 1...7.
    func customSetting(slot: Int) async throws -> FujifilmCustomSetting

    /// Writes one stored custom slot with `XSDK_SetCustomSettingParameter`.
    /// `values` holds 23 raw entries for property codes 0xD18E...0xD1A4;
    /// returns the per-property status codes (at least 23 entries).
    func setCustomSetting(slot: Int, name: String, values: [Int]) async throws -> [Int]

    /// Downloads the camera's complete settings backup with
    /// `XSDK_GetBackupSettings` (read-only).
    func backupSettings() async throws -> Data
}

extension FujifilmCameraSession {
    /// Older or partial session implementations report Color Temperature as
    /// unsupported unless they explicitly implement the SDK calls.
    func whiteBalanceModes() async throws -> [Int] {
        throw FujifilmSDKError.callFailed(
            operation: "XSDK_CapWBMode",
            apiCode: FujifilmSDK.API.capWBMode,
            errorCode: FujifilmSDKErrorCode.unsupported
        )
    }

    func whiteBalanceColorTemperatures() async throws -> [Int] {
        throw FujifilmSDKError.callFailed(
            operation: "XSDK_CapWBColorTemp",
            apiCode: FujifilmSDK.API.capWBColorTemp,
            errorCode: FujifilmSDKErrorCode.unsupported
        )
    }

    func setColorTemperature(_ kelvin: Int) async throws {
        throw FujifilmSDKError.callFailed(
            operation: "XSDK_SetWBColorTemp",
            apiCode: FujifilmSDK.API.setWBColorTemp,
            errorCode: FujifilmSDKErrorCode.unsupported
        )
    }

    func colorTemperature() async throws -> Int {
        throw FujifilmSDKError.callFailed(
            operation: "XSDK_GetWBColorTemp",
            apiCode: FujifilmSDK.API.getWBColorTemp,
            errorCode: FujifilmSDKErrorCode.unsupported
        )
    }
}

// MARK: - Live SDK backend

enum FujifilmSDKDiagnostics {
    static func error(operation: String, handle: UnsafeMutableRawPointer?) -> FujifilmSDKError {
        var apiCode = 0
        var errorCode = 0
        if fuji_sdk_is_loaded() != 0 {
            _ = fuji_sdk_get_error_number(handle, &apiCode, &errorCode)
        }
        if errorCode == FujifilmSDKErrorCode.communication || errorCode == FujifilmSDKErrorCode.timeout {
            return .connectionLost(operation: operation)
        }
        return .callFailed(operation: operation, apiCode: apiCode, errorCode: errorCode)
    }
}

/// Loads `XAPI.bundle` from the app bundle at runtime and calls the Fujifilm
/// SDK through the C bridge. See the SDK Programming Reference sections 1.1.2,
/// 2 (state diagram S0–S3) and 4.1.
actor LiveFujifilmSDKBackend: FujifilmSDKBackend {
    private let bundlePath: String?
    private var loaded = false
    private var initialized = false

    init(bundlePath: String? = Bundle.main.path(forResource: "XAPI", ofType: "bundle")) {
        self.bundlePath = bundlePath
    }

    func initialize() async throws {
        if initialized { return }
        guard let bundlePath, !bundlePath.isEmpty else {
            throw FujifilmSDKError.libraryUnavailable
        }
        if !loaded {
            guard fuji_sdk_load(bundlePath) == 0 else {
                throw FujifilmSDKError.libraryUnavailable
            }
            loaded = true
        }
        let result = fuji_sdk_init()
        guard result == 0 else {
            throw FujifilmSDKDiagnostics.error(operation: "XSDK_Init", handle: nil)
        }
        initialized = true
    }

    func shutdown() async {
        guard initialized else { return }
        // SDK manual section 4.1.3.3: wait at least 600 ms after XSDK_Close()
        // before calling XSDK_Exit().
        try? await Task.sleep(for: .milliseconds(600))
        _ = fuji_sdk_exit()
        initialized = false
        if loaded {
            fuji_sdk_unload()
            loaded = false
        }
    }

    func detectCameras() async throws -> [FujifilmDetectedCamera] {
        guard initialized else { throw FujifilmSDKError.notInitialized }
        var count = 0
        let result = fuji_sdk_detect_usb(&count)
        guard result == 0 else {
            throw FujifilmSDKDiagnostics.error(operation: "XSDK_Detect", handle: nil)
        }
        guard count > 0 else { return [] }
        return (0..<count).map { FujifilmDetectedCamera(index: $0) }
    }

    func openCamera(_ camera: FujifilmDetectedCamera) async throws -> any FujifilmCameraSession {
        guard initialized else { throw FujifilmSDKError.notInitialized }
        var handle: UnsafeMutableRawPointer?
        var cameraMode = 0
        let result = fuji_sdk_open_enum(camera.index, &handle, &cameraMode)
        guard result == 0, let handle else {
            throw FujifilmSDKDiagnostics.error(operation: "XSDK_OpenEx", handle: nil)
        }
        return LiveFujifilmCameraSession(handle: handle)
    }
}

/// One open camera handle. All calls are serialized by the actor.
actor LiveFujifilmCameraSession: FujifilmCameraSession {
    private let handle: UnsafeMutableRawPointer
    private var closed = false

    init(handle: UnsafeMutableRawPointer) {
        self.handle = handle
    }

    private func perform(_ operation: String, _ body: () -> Int32) async throws {
        var attempts = 0
        while true {
            let result = body()
            if result == 0 { return }
            let error = FujifilmSDKDiagnostics.error(operation: operation, handle: handle)
            if error.isTransientBusy, attempts < 3 {
                attempts += 1
                try? await Task.sleep(for: .milliseconds(150))
                continue
            }
            throw error
        }
    }

    func deviceInfo() async throws -> FujifilmDeviceInfo {
        var product = [CChar](repeating: 0, count: 256)
        var firmware = [CChar](repeating: 0, count: 256)
        var serial = [CChar](repeating: 0, count: 256)
        var interface = [CChar](repeating: 0, count: 256)
        let handle = self.handle
        try await perform("XSDK_GetDeviceInfo") {
            fuji_sdk_get_device_info(handle, &product, &firmware, &serial, &interface, 256)
        }
        return FujifilmDeviceInfo(
            product: decodeCString(product),
            firmware: decodeCString(firmware),
            serialNumber: decodeCString(serial),
            interfaceType: decodeCString(interface)
        )
    }

    func supportedAPICodes() async throws -> Set<Int> {
        var count = 0
        let first = fuji_sdk_get_supported_api_codes(handle, nil, 0, &count)
        guard first == 0 else {
            throw FujifilmSDKDiagnostics.error(operation: "XSDK_GetDeviceInfoEx", handle: handle)
        }
        guard count > 0 else { return [] }
        var codes = [Int](repeating: 0, count: count)
        var fetched = 0
        let result = fuji_sdk_get_supported_api_codes(handle, &codes, count, &fetched)
        guard result == 0 else {
            throw FujifilmSDKDiagnostics.error(operation: "XSDK_GetDeviceInfoEx", handle: handle)
        }
        if fetched < codes.count {
            codes.removeLast(codes.count - fetched)
        }
        return Set(codes)
    }

    func priorityModes() async throws -> [Int] {
        var count = 0
        let first = fuji_sdk_cap_priority_mode(handle, nil, 0, &count)
        guard first == 0 else {
            throw FujifilmSDKDiagnostics.error(operation: "XSDK_CapPriorityMode", handle: handle)
        }
        guard count > 0 else { return [] }
        var modes = [Int](repeating: 0, count: count)
        var fetched = 0
        let result = fuji_sdk_cap_priority_mode(handle, &modes, count, &fetched)
        guard result == 0 else {
            throw FujifilmSDKDiagnostics.error(operation: "XSDK_CapPriorityMode", handle: handle)
        }
        if fetched < modes.count {
            modes.removeLast(modes.count - fetched)
        }
        return modes
    }

    func setPriorityMode(_ mode: Int) async throws {
        let handle = self.handle
        try await perform("XSDK_SetPriorityMode") {
            fuji_sdk_set_priority_mode(handle, mode)
        }
    }

    func currentMode() async throws -> Int {
        var mode = 0
        let handle = self.handle
        try await perform("XSDK_GetMode") {
            fuji_sdk_get_mode(handle, &mode)
        }
        return mode
    }

    func setMode(_ mode: Int) async throws {
        let handle = self.handle
        try await perform("XSDK_SetMode") {
            fuji_sdk_set_mode(handle, mode)
        }
    }

    func driveMode() async throws -> Int {
        var mode = 0
        let handle = self.handle
        try await perform("XSDK_GetDriveMode") {
            fuji_sdk_get_drive_mode(handle, &mode)
        }
        return mode
    }

    func setDriveMode(_ mode: Int) async throws {
        let handle = self.handle
        try await perform("XSDK_SetDriveMode") {
            fuji_sdk_set_drive_mode(handle, mode)
        }
    }

    func setDynamicRange(_ value: Int) async throws {
        let handle = self.handle
        try await perform("XSDK_SetDynamicRange") {
            fuji_sdk_set_dynamic_range(handle, value)
        }
    }

    func setWBMode(_ value: Int) async throws {
        let handle = self.handle
        try await perform("XSDK_SetWBMode") {
            fuji_sdk_set_wb_mode(handle, value)
        }
    }

    private func requireWBColorTemperature(_ operation: String, apiCode: Int) throws {
        guard fuji_sdk_has_wb_color_temp() != 0 else {
            throw FujifilmSDKError.callFailed(
                operation: operation,
                apiCode: apiCode,
                errorCode: FujifilmSDKErrorCode.unsupported
            )
        }
    }

    func setColorTemperature(_ kelvin: Int) async throws {
        try requireWBColorTemperature("XSDK_SetWBColorTemp", apiCode: FujifilmSDK.API.setWBColorTemp)
        let handle = self.handle
        try await perform("XSDK_SetWBColorTemp") {
            fuji_sdk_set_wb_color_temp(handle, kelvin)
        }
    }

    func setProp(operation: String, apiCode: Int, param: Int, values: [Int]) async throws {
        let handle = self.handle
        switch values.count {
        case 1:
            let value = values[0]
            try await perform(operation) {
                fuji_sdk_set_prop1(handle, apiCode, param, value)
            }
        case 2:
            let value1 = values[0]
            let value2 = values[1]
            try await perform(operation) {
                fuji_sdk_set_prop2(handle, apiCode, param, value1, value2)
            }
        case 3:
            let value1 = values[0]
            let value2 = values[1]
            let value3 = values[2]
            try await perform(operation) {
                fuji_sdk_set_prop3(handle, apiCode, param, value1, value2, value3)
            }
        default:
            throw FujifilmSDKError.callFailed(
                operation: operation,
                apiCode: apiCode,
                errorCode: FujifilmSDKErrorCode.parameter
            )
        }
    }

    func close() async {
        guard !closed else { return }
        closed = true
        _ = fuji_sdk_close(handle)
    }

    // MARK: Read-only getters

    func dynamicRange() async throws -> Int {
        let handle = self.handle
        var value = 0
        try await perform("XSDK_GetDynamicRange") {
            fuji_sdk_get_dynamic_range(handle, &value)
        }
        return value
    }

    func wbMode() async throws -> Int {
        let handle = self.handle
        var value = 0
        try await perform("XSDK_GetWBMode") {
            fuji_sdk_get_wb_mode(handle, &value)
        }
        return value
    }

    func whiteBalanceModes() async throws -> [Int] {
        try requireWBColorTemperature("XSDK_CapWBMode", apiCode: FujifilmSDK.API.capWBMode)
        let handle = self.handle
        var count = 0
        try await perform("XSDK_CapWBMode") {
            fuji_sdk_cap_wb_mode(handle, nil, 0, &count)
        }
        guard count > 0 else { return [] }
        var modes = [Int](repeating: 0, count: count)
        var fetched = 0
        try await perform("XSDK_CapWBMode") {
            fuji_sdk_cap_wb_mode(handle, &modes, count, &fetched)
        }
        if fetched < modes.count {
            modes.removeLast(modes.count - fetched)
        }
        return modes
    }

    func whiteBalanceColorTemperatures() async throws -> [Int] {
        try requireWBColorTemperature("XSDK_CapWBColorTemp", apiCode: FujifilmSDK.API.capWBColorTemp)
        let handle = self.handle
        var count = 0
        try await perform("XSDK_CapWBColorTemp") {
            fuji_sdk_cap_wb_color_temp(handle, nil, 0, &count)
        }
        guard count > 0 else { return [] }
        var values = [Int](repeating: 0, count: count)
        var fetched = 0
        try await perform("XSDK_CapWBColorTemp") {
            fuji_sdk_cap_wb_color_temp(handle, &values, count, &fetched)
        }
        if fetched < values.count {
            values.removeLast(values.count - fetched)
        }
        return values
    }

    func colorTemperature() async throws -> Int {
        try requireWBColorTemperature("XSDK_GetWBColorTemp", apiCode: FujifilmSDK.API.getWBColorTemp)
        let handle = self.handle
        var value = 0
        try await perform("XSDK_GetWBColorTemp") {
            fuji_sdk_get_wb_color_temp(handle, &value)
        }
        return value
    }

    func readPropValue(operation: String, apiCode: Int, param: Int) async throws -> Int {
        let handle = self.handle
        var value = 0
        try await perform(operation) {
            fuji_sdk_get_prop1(handle, apiCode, param, &value)
        }
        return value
    }

    func readPropPair(operation: String, apiCode: Int, param: Int) async throws -> (Int, Int) {
        let handle = self.handle
        var value1 = 0
        var value2 = 0
        try await perform(operation) {
            fuji_sdk_get_prop2(handle, apiCode, param, &value1, &value2)
        }
        return (value1, value2)
    }

    func whiteBalanceTune(wbMode: Int) async throws -> (r: Int, b: Int) {
        let handle = self.handle
        var r = 0
        var b = 0
        try await perform("GetWhiteBalanceTune") {
            fuji_sdk_get_white_balance_tune(handle, wbMode, &r, &b)
        }
        return (r, b)
    }

    // MARK: Stored custom slots (RAW CONV./BACKUP RESTORE mode)

    func customSetting(slot: Int) async throws -> FujifilmCustomSetting {
        guard (1...7).contains(slot) else {
            throw FujifilmSDKError.callFailed(
                operation: "GetCustomSettingParameter",
                apiCode: 0x1389,
                errorCode: FujifilmSDKErrorCode.parameter
            )
        }
        guard fuji_sdk_has_custom_setting_parameter() != 0 else {
            throw FujifilmSDKError.callFailed(
                operation: "GetCustomSettingParameter",
                apiCode: 0x1389,
                errorCode: FujifilmSDKErrorCode.unsupported
            )
        }
        let handle = self.handle
        var name = [CChar](repeating: 0, count: 256)
        let count = FujifilmSDK.CustomSetting.propertyCount
        var values = [Int](repeating: 0, count: count)
        var errors = [Int](repeating: 0, count: count)
        let slotValue = slot
        try await perform("GetCustomSettingParameter") {
            fuji_sdk_get_custom_setting_parameter(
                handle,
                slotValue,
                &name,
                Int32(name.count),
                &values,
                &errors,
                Int32(count)
            )
        }
        let optionalValues: [Int?] = zip(values, errors).map { value, error in
            error == 0 ? value : nil
        }
        return FujifilmCustomSetting(name: decodeCString(name), values: optionalValues)
    }

    func setCustomSetting(slot: Int, name: String, values: [Int]) async throws -> [Int] {
        let count = FujifilmSDK.CustomSetting.propertyCount
        guard (1...7).contains(slot), values.count == count else {
            throw FujifilmSDKError.callFailed(
                operation: "SetCustomSettingParameter",
                apiCode: 0x1388,
                errorCode: FujifilmSDKErrorCode.parameter
            )
        }
        guard fuji_sdk_has_set_custom_setting_parameter() != 0 else {
            throw FujifilmSDKError.callFailed(
                operation: "SetCustomSettingParameter",
                apiCode: 0x1388,
                errorCode: FujifilmSDKErrorCode.unsupported
            )
        }
        let handle = self.handle
        var input = values
        let resultCount = 64
        var results = [Int](repeating: 0, count: resultCount)
        let slotValue = slot
        let slotName = name
        try await perform("SetCustomSettingParameter") {
            fuji_sdk_set_custom_setting_parameter(
                handle,
                slotValue,
                slotName,
                &input,
                &results,
                Int32(resultCount)
            )
        }
        return results
    }

    // MARK: Complete camera settings backup

    func backupSettings() async throws -> Data {
        guard fuji_sdk_has_backup_settings() != 0 else {
            throw FujifilmSDKError.callFailed(
                operation: "GetBackupSettings",
                apiCode: FujifilmSDK.API.getBackupSettings,
                errorCode: FujifilmSDKErrorCode.unsupported
            )
        }
        let handle = self.handle
        var size = 0
        try await perform("GetBackupSettings") {
            fuji_sdk_get_backup_settings(handle, nil, 0, &size)
        }
        guard size > 0, size <= 8_000_000 else {
            throw FujifilmSDKError.callFailed(
                operation: "GetBackupSettings",
                apiCode: FujifilmSDK.API.getBackupSettings,
                errorCode: FujifilmSDKErrorCode.parameter
            )
        }
        var buffer = [UInt8](repeating: 0, count: size)
        var received = size
        let capacity = size
        try await perform("GetBackupSettings") {
            fuji_sdk_get_backup_settings(handle, &buffer, capacity, &received)
        }
        guard received > 0, received <= buffer.count else {
            throw FujifilmSDKError.callFailed(
                operation: "GetBackupSettings",
                apiCode: FujifilmSDK.API.getBackupSettings,
                errorCode: FujifilmSDKErrorCode.parameter
            )
        }
        return Data(buffer.prefix(received))
    }
}

private func decodeCString(_ buffer: [CChar]) -> String {
    let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
    return String(decoding: bytes, as: UTF8.self)
}
