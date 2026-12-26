import Foundation
import IOKit

/// Reads this Mac's hardware serial number from the I/O Registry.
/// The Premium licence is locked to this serial: one licence, one Mac,
/// non-transferable. Copying the app to another Mac locks Premium again.
enum DeviceSerial {

    /// e.g. "C02ABC123XYZ". Returns nil only if IOKit has no serial
    /// (some virtual machines); the UI then explains the problem.
    static var current: String? {
        let service = IOServiceGetMatchingService(
            kIOMasterPortDefault,
            IOServiceMatching("IOPlatformExpertDevice")
        )
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        guard let value = IORegistryEntryCreateCFProperty(
            service,
            "IOPlatformSerialNumber" as CFString,
            kCFAllocatorDefault,
            0
        ) else { return nil }

        let serial = (value.takeRetainedValue() as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        return (serial?.isEmpty == false) ? serial : nil
    }
}
