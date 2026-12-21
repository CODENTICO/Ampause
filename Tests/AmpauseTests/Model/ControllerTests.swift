import Foundation
import Testing

@testable import PowerKit

@Test func allowedCommands() {
    for number in UInt8.min...UInt8.max {
        let decoded = Command(byte: number)
        if (1...6).contains(number) || (10...100).contains(number) {
            #expect(decoded?.byte == number)
        } else {
            #expect(decoded == nil)
        }
    }
}

@Test func thresholdsAndOrder() throws {
    let hw = TestHardware()
    let control = Controller(hw)
    try control.apply(.limit(80))
    #expect(hw.writes.isEmpty)
    try control.apply(.limit(67))
    #expect(hw.writes == [.active, .upper, .lower, .active])
    #expect(hw.values == [.active: 2, .upper: 67, .lower: 65, .adapter: 0])
    try control.apply(.limit(100))
    #expect(hw.values[.active] == 0)
    #expect(try PowerSettings(reading: hw).limit == 100)
    try control.apply(.limit(10))
    #expect(hw.values[.lower] == 8)
    #expect(hw.values[.active] == 2)
}

@Test func disconnectRestoresAdapterAndLimitIndependently() throws {
    let hw = TestHardware()
    hw.values[.active] = 0
    let controller = Controller(hw, waitForAdapter: {})
    try controller.apply(.limit(80))
    try controller.apply(.batteryHour)
    hw.rejectOnce = .adapter
    #expect(throws: ControlError.refused) { try controller.monitor(exiting: true) }
    #expect(hw.values[.active] == 0 && hw.values[.adapter] == 1)
    try controller.monitor(exiting: true)
    #expect(hw.values[.adapter] == 0)
    let writes = hw.writes
    try controller.apply(.finish)
    #expect(hw.writes == writes)
}

@Test func failedWriteDoesNotReplaceThePreviousSessionLimit() throws {
    let hw = TestHardware()
    hw.values[.lower] = 72
    let baseline = hw.values
    let controller = Controller(hw)
    try controller.apply(.limit(73))
    hw.rejectOnce = .lower
    #expect(throws: ControlError.refused) { try controller.apply(.limit(85)) }
    #expect(hw.values[.upper] == 73)
    try controller.monitor(exiting: true)
    #expect(hw.values == baseline)
}

@Test func failClosed() {
    let hw = TestHardware()
    let control = Controller(hw)
    #expect(throws: ControlError.invalid) { try control.apply(.limit(101)) }
    #expect(throws: ControlError.invalid) { try control.apply(.limit(-1)) }
    hw.values[.active] = 3
    #expect(throws: ControlError.unsupported) { try control.apply(.battery) }
    hw.values[.active] = 2
    hw.values.removeValue(forKey: .upper)
    #expect(throws: ControlError.unsupported) { try control.apply(.limit(90)) }
    #expect(hw.writes.isEmpty)
}

@Test func rollbackOnRefusedOrIgnoredWrite() {
    let hw = TestHardware()
    let control = Controller(hw, waitForAdapter: {})
    let before = hw.values
    hw.rejectOnce = .lower
    #expect(throws: ControlError.refused) { try control.apply(.limit(66)) }
    #expect(hw.values == before)
    hw.ignoreOnce = .lower
    #expect(throws: ControlError.verification) { try control.apply(.limit(89)) }
    #expect(hw.values == before)
    hw.ignoreOnce = .adapter
    #expect(throws: ControlError.batteryUnconfirmed) { try control.apply(.battery) }
    #expect(hw.values == before)
}

@Test func restoreAdapterOnTimeoutAndLowCharge() throws {
    let hw = TestHardware()
    let control = Controller(hw)
    let start = Date()
    try control.apply(.batteryHour, now: start)
    #expect(hw.values[.adapter] == 1)
    try control.monitor(now: start.addingTimeInterval(3599))
    #expect(hw.values[.adapter] == 1)
    try control.monitor(now: start.addingTimeInterval(3600))
    #expect(hw.values[.adapter] == 0)
    try control.apply(.battery)
    hw.level = 20
    try control.monitor()
    #expect(hw.values[.adapter] == 0)
    #expect(throws: ControlError.low) { try control.apply(.battery) }
    #expect(!control.needsMonitoring)
}

@Test func unplugAndRestore() throws {
    let hw = TestHardware()
    let control = Controller(hw)
    try control.apply(.battery)
    hw.online = false
    #expect(throws: ControlError.inactive) { try control.apply(.fullOnce) }
    try control.apply(.mains)
    #expect(hw.values[.adapter] == 0)
    #expect(throws: ControlError.inactive) { try control.apply(.battery) }
    hw.online = true
    try control.apply(.battery)
    try control.monitor(exiting: true)
    #expect(hw.values[.adapter] == 0)
}

@Test func restoreOnFullCancelOrExit() throws {
    let hw = TestHardware()
    hw.values[.lower] = 73
    let original = hw.values
    let control = Controller(hw)
    try control.apply(.fullOnce)
    #expect(hw.values[.active] == 0)
    #expect(throws: ControlError.invalid) { try control.apply(.limit(90)) }
    #expect(throws: ControlError.inactive) { try control.apply(.battery) }
    try control.apply(.cancelFull)
    #expect(hw.values == original)
    try control.apply(.fullOnce)
    try control.monitor(exiting: true)
    #expect(hw.values == original)
    try control.apply(.fullOnce)
    hw.level = 100
    try control.monitor()
    #expect(hw.values == original)
    #expect(!control.needsMonitoring)
}

@Test func reverseDirectionAndRestoreWhileOffline() throws {
    let hw = TestHardware()
    let control = Controller(hw)
    try control.apply(.batteryHour)
    try control.apply(.limit(65))
    #expect(hw.values[.adapter] == 1)
    hw.online = false
    try control.apply(.mains)
    #expect(hw.values[.adapter] == 0)
    #expect(hw.values[.upper] == 65)
    #expect(hw.values[.lower] == 63)
    #expect(!control.needsMonitoring)
}

@Test func failedSwitchDoesNotClaimAdapter() {
    let hw = TestHardware()
    let control = Controller(hw)
    hw.rejectOnce = .adapter
    #expect(throws: ControlError.refused) { try control.apply(.battery) }
    #expect(!control.needsMonitoring)
    #expect(hw.values[.adapter] == 0)
}

@Test func repeatedCommandsCannotDelayAdapterRecovery() throws {
    let hw = TestHardware()
    let control = Controller(hw)
    let start = Date()
    try control.apply(.batteryHour, now: start)
    try control.apply(.limit(65), now: start.addingTimeInterval(3600))
    #expect(hw.values[.adapter] == 0)
    #expect(!control.needsMonitoring)
    try control.apply(.battery)
    hw.level = 20
    try control.apply(.limit(80))
    #expect(hw.values[.adapter] == 0)
    #expect(!control.needsMonitoring)
}

@Test(arguments: [false, true])
func adapterRecoveryDoesNotDependOnChargeThresholds(manual: Bool) throws {
    let hw = TestHardware()
    let controller = Controller(hw)
    try controller.apply(.battery)
    hw.values[.upper] = nil
    hw.level = 20
    if manual {
        try controller.apply(.mains)
    } else {
        try controller.monitor()
    }
    #expect(hw.values[.adapter] == 0)
    #expect(!controller.needsMonitoring)
    #expect(hw.writes == [.adapter, .adapter])
}

@Test func invalidAdapterReadingPreventsRecoveryWrite() {
    let hw = TestHardware()
    hw.values[.adapter] = 3
    #expect(throws: ControlError.unsupported) { try Controller(hw).apply(.mains) }
    #expect(hw.writes.isEmpty)
}

@Test func topUpRecoveryOnlyRequiresReadableThresholds() throws {
    let hw = TestHardware()
    let controller = Controller(hw)
    try controller.apply(.fullOnce)
    hw.values[.adapter] = nil
    try controller.monitor(exiting: true)
    #expect(try PowerSettings.readRegisters(from: hw).thresholds == Thresholds(upper: 80, lower: 78))
    #expect(!controller.needsMonitoring)
    #expect(throws: ControlError.unsupported) { try controller.apply(.limit(65)) }
    #expect(hw.values[.upper] == 80)
}

@Test func externalLimitTakesPrecedenceOverTemporaryTopUp() throws {
    let hw = TestHardware()
    let controller = Controller(hw)
    try controller.apply(.fullOnce)
    try Controller(hw).apply(.limit(65))
    let writes = hw.writes
    try controller.monitor(exiting: true)
    #expect(!controller.needsMonitoring)
    #expect(hw.writes == writes)
    #expect(try PowerSettings(reading: hw).limit == 65)
}

@Test func unavailableCancelCannotDelayLowBatteryRecovery() throws {
    let hw = TestHardware()
    let controller = Controller(hw)
    try controller.apply(.battery)
    hw.level = 20
    #expect(throws: ControlError.invalid) { try controller.apply(.cancelFull) }
    #expect(hw.values[.adapter] == 0)
    #expect(!controller.needsMonitoring)
}

@Test func monitorReleasesExternallyRestoredModes() throws {
    let hw = TestHardware()
    let controller = Controller(hw)
    try controller.apply(.batteryHour)
    hw.values[.adapter] = 0
    try controller.monitor()
    #expect(!controller.needsMonitoring)
    try controller.apply(.fullOnce)
    try Controller(hw).apply(.limit(65))
    try controller.monitor()
    #expect(!controller.needsMonitoring)
    try controller.apply(.limit(70))
    #expect(try PowerSettings(reading: hw).limit == 70)
}

@Test func recoveryRetriesAfterAnUnconfirmedWrite() throws {
    let hw = TestHardware()
    let controller = Controller(hw, waitForAdapter: {})
    try controller.apply(.battery)
    hw.ignoreOnce = .adapter
    hw.level = 19
    #expect(throws: ControlError.verification) { try controller.monitor() }
    #expect(controller.needsMonitoring)
    try controller.monitor()
    #expect(!controller.needsMonitoring)
    #expect(hw.values[.adapter] == 0)
}

@Test(arguments: [Command.battery, .batteryHour])
func adapterWaitsForControllerAndSystem(_ command: Command) throws {
    let hw = TestHardware()
    hw.level = 83
    let before = hw.values
    hw.ignoreOnce = .adapter
    hw.sourceFollowsAdapter = false
    var ticks = 0
    let controller = Controller(hw) {
        ticks += 1
        switch ticks {
        case 1: hw.values[.adapter] = 1
        case 2: hw.controllerError = .unavailable
        case 3: hw.controllerError = nil
        case 4: hw.sourceFollowsAdapter = true
        default: break
        }
    }
    try controller.apply(command)
    #expect(ticks == 5)
    #expect(controller.needsMonitoring)
    #expect(hw.writes == [.adapter])
    #expect(try !hw.battery().onAC)
    try controller.apply(.mains)
    #expect(try hw.battery().onAC)
    #expect(!controller.needsMonitoring)
    #expect(hw.values == before)
    #expect(hw.writes == [.adapter, .adapter])
}

@Test func adapterReadbackAloneCannotConfirmBatteryPower() {
    let hw = TestHardware()
    hw.sourceFollowsAdapter = false
    let before = hw.values
    let controller = Controller(hw, waitForAdapter: {})
    #expect(throws: ControlError.batteryUnconfirmed) { try controller.apply(.battery) }
    #expect(!controller.needsMonitoring)
    #expect(hw.writes == [.adapter, .adapter])
    #expect(hw.values == before)
}

@Test func adapterRecoveryContinuesWhenRollbackIsIgnored() throws {
    let hw = TestHardware()
    hw.sourceFollowsAdapter = false
    var rejectRestore = true
    let controller = Controller(hw) {
        if rejectRestore { hw.ignoreOnce = .adapter }
    }
    #expect(throws: ControlError.rollback) { try controller.apply(.batteryHour) }
    #expect(controller.needsMonitoring)
    rejectRestore = false
    hw.ignoreOnce = nil
    try controller.monitor()
    #expect(!controller.needsMonitoring)
    #expect(hw.values[.adapter] == 0)
    #expect(hw.writes == [.adapter, .adapter, .adapter])
}

@Test func returnToAdapterWaitsForStableReadbackWithoutCable() throws {
    let hw = TestHardware()
    hw.values[.adapter] = 1
    hw.online = false
    hw.ignoreOnce = .adapter
    var ticks = 0
    let controller = Controller(hw) {
        ticks += 1
        switch ticks {
        case 1, 3: hw.values[.adapter] = 0
        case 2: hw.values[.adapter] = 1
        default: break
        }
    }
    try controller.apply(.mains)
    #expect(ticks == 4)
    #expect(hw.writes == [.adapter])
    #expect(hw.values[.adapter] == 0)
    #expect(try !hw.battery().onAC)
}
