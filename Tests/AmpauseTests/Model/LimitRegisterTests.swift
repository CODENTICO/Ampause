import Testing

@testable import PowerKit

private func inactiveDevice(_ upper: Int = 95, _ lower: Int = 81) -> TestHardware {
    let hw = TestHardware()
    hw.values[.active] = 0
    hw.values[.upper] = upper
    hw.values[.lower] = lower
    return hw
}

@Test(arguments: [(0, 0), (100, 100), (95, 81), (0, 64), (80, 78)])
func inactiveFieldsSurviveEditsAndDisconnect(upper: Int, lower: Int) throws {
    let hw = inactiveDevice(upper, lower)
    let initial = hw.values
    let control = Controller(hw)
    #expect(try PowerSettings(reading: hw).limit == 100)
    try control.apply(.limit(65))
    try control.apply(.limit(90))
    try control.monitor(exiting: true)
    #expect(hw.values == initial)
    let count = hw.writes.count
    try control.apply(.finish)
    #expect(hw.writes.count == count)
}

@Test func invalidInactiveValuesBlockWrites() {
    let hw = inactiveDevice(101, 90)
    #expect(throws: ControlError.unsupported) { try Controller(hw).apply(.limit(80)) }
    #expect(hw.writes.isEmpty)
}

@Test func ignoredActivationClearPreventsAnyThresholdWrite() {
    let hw = TestHardware()
    hw.ignoreOnce = .active
    #expect(throws: ControlError.verification) { try Controller(hw).apply(.limit(66)) }
    #expect(hw.writes == [.active])
}

@Test func rollbackRestoresInactiveBoundsAfterPartialChange() {
    let hw = inactiveDevice()
    let initial = hw.values
    hw.rejectOnce = .lower
    #expect(throws: ControlError.refused) { try Controller(hw).apply(.limit(80)) }
    #expect(hw.values == initial)
}

@Test func ignoredInactiveWriteIsDetectedAndExitCanRetry() throws {
    let hw = inactiveDevice()
    let initial = hw.values
    let control = Controller(hw)
    try control.apply(.limit(80))
    let managed = hw.values
    hw.ignoreOnce = .lower
    #expect(throws: ControlError.verification) { try control.apply(.finish) }
    #expect(hw.values == managed)
    try control.apply(.finish)
    #expect(hw.values == initial)
}

@Test(arguments: [false, true])
func topUpRestoresInactiveSnapshotUnlessChangedExternally(external: Bool) throws {
    let hw = inactiveDevice()
    let initial = hw.values
    let control = Controller(hw)
    try control.apply(.limit(80))
    try control.apply(.fullOnce)
    if external { hw.values[.lower] = 65 }
    let beforeQuit = hw.values
    try control.apply(.finish)
    #expect(hw.values == (external ? beforeQuit : initial))
}

@Test func inactiveChangeWhileAuthorizingCannotBeOverwritten() throws {
    let hw = inactiveDevice()
    let snapshot = try PowerSettings.readRegisters(from: hw)
    let request = LimitContext(expected: snapshot, original: snapshot, keepOnQuit: false)
    hw.values[.upper] = 91
    #expect(throws: ControlError.limitChanged) { try Controller(hw).apply(.limit(80, context: request)) }
    #expect(hw.writes.isEmpty)
}
