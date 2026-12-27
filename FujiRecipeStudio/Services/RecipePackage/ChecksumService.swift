import CryptoKit
import Foundation

/// SHA-256 checksum helpers shared by the package, compression and thumbnail
/// services. Checksums are stored as `"sha256:<64 lowercase hex digits>"`.
enum ChecksumService {
    static let algorithm = "sha256"
    static let prefix = "sha256:"
    static let hexLength = 64

    /// Lowercase hexadecimal SHA-256 digest of `data`.
    static func hexDigest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Canonical `"sha256:<hex>"` checksum of `data`.
    static func checksum(_ data: Data) -> String {
        prefix + hexDigest(data)
    }

    /// Returns the canonical `"sha256:<hex>"` form when `value` is a valid
    /// SHA-256 checksum, otherwise `nil`.
    static func normalized(_ value: String) -> String? {
        let lower = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let hex = lower.hasPrefix(prefix) ? String(lower.dropFirst(prefix.count)) : lower
        guard hex.count == hexLength, hex.allSatisfy({ $0.isHexDigit }) else { return nil }
        return prefix + hex
    }

    static func isValid(_ value: String) -> Bool {
        normalized(value) != nil
    }

    /// The 64 hex digits of a valid checksum, without the `sha256:` prefix.
    static func hexPart(_ value: String) -> String? {
        normalized(value).map { String($0.dropFirst(prefix.count)) }
    }

    static func verify(_ data: Data, matches value: String) -> Bool {
        guard let normalized = normalized(value) else { return false }
        return checksum(data) == normalized
    }

    static func verify(dataAt url: URL, matches value: String) -> Bool {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return false }
        return verify(data, matches: value)
    }
}
