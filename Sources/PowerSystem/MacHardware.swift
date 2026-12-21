import IOKit
import PowerKit
import SMCBridge

package final class MacHardware: Hardware {
    private var connection: UInt32 = 0
    private var adapter: SMCField?

    package init() throws {
        guard power_open(&connection) == 0 else { throw ControlError.unavailable }
    }
    deinit { power_close(connection) }

    // BRSC is read-only here. Firmware compares its thresholds with this
    // percentage, which can differ from the percentage shown by macOS.
    package func firmwareCharge() -> Int? {
        var length: UInt32 = 0
        var format: UInt32 = 0
        var value: UInt32 = 0
        guard power_read(connection, 0x4252_5343, &length, &format, &value) == 0,
            length == 1, format == 0x7569_3820, value <= 100
        else { return nil }
        return Int(value)
    }

    private func resolve(_ field: Register) throws -> SMCField {
        switch field {
        case .active: return .active
        case .upper: return .upper
        case .lower: return .lower
        case .adapter:
            // Use one field for the entire transaction, including recovery.
            if let adapter { return adapter }
            let selected = try SMCField.selectAdapter(read: readIfPresent)
            adapter = selected
            return selected
        }
    }

    private func readIfPresent(_ field: SMCField) throws -> Int? {
        var length: UInt32 = 0
        var format: UInt32 = 0
        var value: UInt32 = 0
        let result = power_read(connection, field.key, &length, &format, &value)
        if result == 0x84 && length == 0 { return nil }  // Key missing during the key-info query.
        guard result == 0 else {
            throw result == kIOReturnUnsupported ? ControlError.unsupported : ControlError.unavailable
        }
        return try field.decode(length: length, format: format, value: value)
    }

    package func read(_ field: Register) throws -> Int {
        guard let value = try readIfPresent(resolve(field)) else { throw ControlError.unsupported }
        return value
    }

    package func write(_ value: Int, to field: Register) throws {
        let target = try resolve(field)
        guard power_write(connection, target.key, try target.encode(value)) == 0
        else { throw ControlError.refused }
    }

    package func battery() throws -> Battery { try Battery.read() }
}
