import Foundation
import IOKit

/// Shared IOKit helpers. `property` copies a SINGLE key from an IORegistry entry
/// (cheaper than copying the whole property dictionary) and returns it as Any?,
/// nil when the key is absent.
enum IORegistry {
    static func property(_ service: io_service_t, _ key: String) -> Any? {
        guard let value = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0) else {
            return nil
        }
        return value.takeRetainedValue()
    }

    /// Reads an integer AppleSmartBattery key, falling back to the nested
    /// `BatteryData` dictionary. Newer firmware/macOS (seen on M4 Max, macOS 27)
    /// no longer publishes `AppleRawCurrentCapacity`, `AppleRawMaxCapacity` or
    /// `DesignCapacity` at the top level — only inside `BatteryData`.
    static func batteryInt(_ service: io_service_t, _ key: String) -> Int? {
        if let value = property(service, key) as? Int { return value }
        let batteryData = property(service, "BatteryData") as? [String: Any]
        return batteryData?[key] as? Int
    }

    /// Same lookup over an already-copied full property dictionary.
    static func batteryInt(_ dict: [String: Any], _ key: String) -> Int? {
        if let value = dict[key] as? Int { return value }
        return (dict["BatteryData"] as? [String: Any])?[key] as? Int
    }
}
