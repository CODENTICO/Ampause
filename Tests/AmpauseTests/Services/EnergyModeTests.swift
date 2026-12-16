import Testing

@testable import PowerKit
@testable import PowerSystem

@Test func modeBytesAreDisjointFromChargeCommands() {
    let sourceModes = EnergySource.allCases.flatMap { source in
        EnergyMode.allCases.map { EnergyModeChange(source: source, mode: $0) }
    }
    #expect(Set(sourceModes.map(\.byte)).count == 6)
    for byte in UInt8.min...UInt8.max {
        let request = EnergyModeChange(byte: byte)
        #expect(request == sourceModes.first { $0.byte == byte })
        if request != nil { #expect(Command(byte: byte) == nil) }
    }
}

@Test func capabilitiesMustBeExplicitForEachSource() throws {
    let high = try #require(
        EnergyModeReader.profile(
            settings: ["LowPowerMode": 2, "HighPowerMode": 0], supportsLow: true, supportsHigh: true))
    #expect(high.selected == .high)
    #expect(high.choices == [.automatic, .low, .high])
    let two = try #require(
        EnergyModeReader.profile(
            settings: ["LowPowerMode": 0, "HighPowerMode": 0], supportsLow: true, supportsHigh: false))
    #expect(two.choices == [.automatic, .low])
    #expect(EnergyModeReader.profile(settings: ["LowPowerMode": 0], supportsLow: false, supportsHigh: false) == nil)
    #expect(EnergyModeReader.profile(settings: ["LowPowerMode": 2], supportsLow: true, supportsHigh: false) == nil)
    #expect(EnergyModeReader.profile(settings: [:], supportsLow: true, supportsHigh: true) == nil)
    for invalid in [-1, 3, 256] {
        #expect(
            EnergyModeReader.profile(settings: ["LowPowerMode": invalid], supportsLow: true, supportsHigh: true) == nil)
    }
}

@Test func energyWritesAreScopedAndVerified() throws {
    let hw = TestHardware()
    hw.modes[.adapter] = EnergyProfile(selected: .automatic, supportsLow: true, supportsHigh: true)
    var commands: [[String]] = []
    let writer = EnergyModeWriter(
        read: { hw.modes },
        run: { args in
            commands.append(args)
            let raw = try #require(UInt8(args[2]))
            let mode = try #require(EnergyMode(rawValue: raw))
            try hw.changeMode(EnergyModeChange(source: args[0] == "-b" ? .battery : .adapter, mode: mode))
        }, wait: {})
    try writer.apply(EnergyModeChange(source: .adapter, mode: .high))
    #expect(hw.modes[.battery]?.selected == .low)
    try writer.apply(EnergyModeChange(source: .battery, mode: .automatic))
    #expect(hw.modes[.adapter]?.selected == .high)
    try writer.apply(EnergyModeChange(source: .battery, mode: .low))
    try writer.apply(EnergyModeChange(source: .adapter, mode: .high))
    #expect(throws: ControlError.modeUnsupported) {
        try writer.apply(EnergyModeChange(source: .battery, mode: .high))
    }
    hw.modes[.adapter] = nil
    #expect(throws: ControlError.modeUnsupported) {
        try writer.apply(EnergyModeChange(source: .adapter, mode: .low))
    }
    #expect(commands == [["-c", "powermode", "2"], ["-b", "lowpowermode", "0"], ["-b", "lowpowermode", "1"]])
    #expect(hw.writes.isEmpty)
}

@Test func delayedAndUnconfirmedModeWrites() throws {
    let hw = TestHardware()
    let request = EnergyModeChange(source: .adapter, mode: .low)
    var attempts = 0
    var writes = 0
    let writer = EnergyModeWriter(
        read: { hw.modes }, run: { _ in writes += 1 },
        wait: {
            attempts += 1
            if attempts == 2 { hw.modes[.adapter] = hw.modes[.battery] }
        })
    try writer.apply(request)
    #expect(writes == 1 && attempts == 2)
    #expect(throws: ControlError.modeUnconfirmed) {
        try writer.apply(EnergyModeChange(source: .adapter, mode: .automatic))
    }
    #expect(writes == 2)
}
