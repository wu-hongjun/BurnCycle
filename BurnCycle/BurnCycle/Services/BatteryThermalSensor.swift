import Foundation
import IOKit

// Private IOHIDEventSystem symbols (exported by IOKit, no public headers). Used
// the same way as the IOReport symbols in SystemMonitor: Apple Silicon only.
@_silgen_name("IOHIDEventSystemClientCreate")
private func IOHIDEventSystemClientCreate(_ allocator: CFAllocator?) -> Unmanaged<AnyObject>?
@_silgen_name("IOHIDEventSystemClientSetMatching")
private func IOHIDEventSystemClientSetMatching(_ client: AnyObject, _ matching: CFDictionary) -> Int32
@_silgen_name("IOHIDEventSystemClientCopyServices")
private func IOHIDEventSystemClientCopyServices(_ client: AnyObject) -> Unmanaged<CFArray>?
@_silgen_name("IOHIDServiceClientCopyProperty")
private func IOHIDServiceClientCopyProperty(_ service: AnyObject, _ key: CFString) -> Unmanaged<AnyObject>?
@_silgen_name("IOHIDServiceClientCopyEvent")
private func IOHIDServiceClientCopyEvent(_ service: AnyObject, _ type: Int64, _ options: Int32, _ timestamp: Int64) -> Unmanaged<AnyObject>?
@_silgen_name("IOHIDEventGetFloatValue")
private func IOHIDEventGetFloatValue(_ event: AnyObject, _ field: Int32) -> Double

/// Fallback battery temperature source for Macs whose AppleSmartBattery entry no
/// longer publishes `Temperature` (seen on M4 Max, macOS 27). Reads the
/// "gas gauge battery" HID thermal sensors and returns the hottest one, so a
/// warm cell is never under-reported.
@MainActor
final class BatteryThermalSensor {
    private static let temperatureEventType: Int64 = 15        // kIOHIDEventTypeTemperature
    private static let temperatureField: Int32 = 15 << 16      // IOHIDEventFieldBase(type)

    private var client: AnyObject?
    private var sensors: [AnyObject] = []
    private var didResolve = false

    /// Hottest battery sensor reading in °C, or nil when none is available.
    func readCelsius() -> Double? {
        resolveSensorsIfNeeded()
        let readings = sensors.compactMap { sensor -> Double? in
            guard let event = IOHIDServiceClientCopyEvent(sensor, Self.temperatureEventType, 0, 0)?
                .takeRetainedValue() else { return nil }
            let value = IOHIDEventGetFloatValue(event, Self.temperatureField)
            // Discard obviously bogus values (disconnected / uncalibrated sensor).
            return (value > 0 && value < 100) ? value : nil
        }
        return readings.max()
    }

    /// Enumerate the battery sensors once; services are stable for the process lifetime.
    private func resolveSensorsIfNeeded() {
        guard !didResolve else { return }
        didResolve = true
        guard let created = IOHIDEventSystemClientCreate(kCFAllocatorDefault)?.takeRetainedValue() else { return }
        client = created
        // Usage page 0xFF00 / usage 5 = Apple vendor temperature sensors.
        let matching = ["PrimaryUsagePage": 0xFF00, "PrimaryUsage": 5] as CFDictionary
        _ = IOHIDEventSystemClientSetMatching(created, matching)
        guard let services = IOHIDEventSystemClientCopyServices(created)?.takeRetainedValue() as? [AnyObject] else { return }
        sensors = services.filter { service in
            let name = IOHIDServiceClientCopyProperty(service, "Product" as CFString)?
                .takeRetainedValue() as? String
            return name?.lowercased().contains("battery") == true
        }
    }
}
