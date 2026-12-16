import PowerKit

/// Keep firmware-specific encodings out of the controller's logical registers.
enum SMCField: String {
    case active = "bfF0"
    case upper = "bfD0"
    case lower = "bfE0"
    case adapter = "CHIE"
    case legacyAdapter = "CH0J"

    var key: UInt32 { rawValue.utf8.reduce(0) { ($0 << 8) | UInt32($1) } }

    private var adapterMask: UInt32? {
        switch self {
        case .adapter: 0x08
        case .legacyAdapter: 0x01
        default: nil
        }
    }

    func decode(length: UInt32, format: UInt32, value: UInt32) throws -> Int {
        let expected: (UInt32, UInt32) =
            switch self {
            case .adapter: (1, 0x6865_785F)  // hex_
            case .legacyAdapter, .active: (1, 0x7569_3820)  // ui8
            case .upper, .lower: (4, 0x7569_3332)  // ui32
            }
        guard (length, format) == expected else { throw ControlError.unsupported }
        guard let adapterMask else { return Int(value) }
        guard value == 0 || value == adapterMask else { throw ControlError.unsupported }
        return value == 0 ? 0 : 1
    }

    func encode(_ value: Int) throws -> UInt32 {
        guard (0...100).contains(value) else { throw ControlError.refused }
        guard let adapterMask else { return UInt32(value) }
        guard value == 0 || value == 1 else { throw ControlError.refused }
        return value == 0 ? 0 : adapterMask
    }

    // Only a missing key permits fallback. Preserve recovery of a legacy override
    // already in effect when opening a connection on dual-key firmware.
    static func selectAdapter(read: (SMCField) throws -> Int?) throws -> SMCField {
        let primary = try read(.adapter)
        if primary == 1 { return .adapter }
        let legacy = try read(.legacyAdapter)
        if legacy == 1 { return .legacyAdapter }
        if primary == 0 { return .adapter }
        if legacy == 0 { return .legacyAdapter }
        throw ControlError.unsupported
    }
}
