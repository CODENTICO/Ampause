import PowerKit
import Testing

@testable import PowerSystem

@Test func adapterEncodingsAreReversible() throws {
    for (field, format, mask): (SMCField, UInt32, UInt32) in [
        (.adapter, 0x6865_785F, 8), (.legacyAdapter, 0x7569_3820, 1),
    ] {
        #expect(try field.encode(0) == 0)
        #expect(try field.encode(1) == mask)
        #expect(try field.decode(length: 1, format: format, value: 0) == 0)
        #expect(try field.decode(length: 1, format: format, value: mask) == 1)
        #expect(throws: ControlError.refused) { try field.encode(2) }
        #expect(throws: ControlError.unsupported) { try field.decode(length: 1, format: format, value: 9) }
        #expect(throws: ControlError.unsupported) { try field.decode(length: 4, format: format, value: 0) }
        #expect(throws: ControlError.unsupported) { try field.decode(length: 1, format: 0, value: 0) }
    }
}

@Test func adapterSelectionPreservesActiveOverride() throws {
    func select(_ primary: Int?, _ legacy: Int?) throws -> SMCField {
        try SMCField.selectAdapter { $0 == .adapter ? primary : legacy }
    }
    #expect(try select(0, 0) == .adapter)
    #expect(try select(1, 0) == .adapter)
    #expect(try select(0, 1) == .legacyAdapter)
    #expect(try select(0, nil) == .adapter)
    #expect(try select(nil, 0) == .legacyAdapter)
    #expect(throws: ControlError.unsupported) { try select(nil, nil) }
}

@Test func failedAdapterReadDoesNotSelectAnotherRegister() {
    for reason in [ControlError.unavailable, .unsupported] {
        #expect(throws: reason) {
            try SMCField.selectAdapter { key in
                if key == .adapter { throw reason }
                return 0
            }
        }
    }
}

@Test func activeAdapterMayBeMirroredByLegacyKey() throws {
    // On the tested dual-key firmware both fields read 8 during discharge.
    // The second field is a mirror, so interpreting it as an independent flag fails.
    var probes: [SMCField] = []
    let selected = try SMCField.selectAdapter { key in
        probes.append(key)
        let format: UInt32 = key == .adapter ? 0x6865_785F : 0x7569_3820
        return try key.decode(length: 1, format: format, value: 8)
    }
    #expect(selected == .adapter)
    #expect(probes == [.adapter])
    #expect(try selected.encode(0) == 0)
}
