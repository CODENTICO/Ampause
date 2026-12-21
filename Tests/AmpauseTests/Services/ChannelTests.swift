import Foundation
import PowerKit
import Testing

@testable import PowerSystem

@Test func privateChannel() throws {
    let token = UUID()
    var client: Channel?
    let server = try Channel.listen(token: token, expectedUser: getuid()) {
        client = try Channel.connect(token: token, user: getuid(), pid: getpid())
    }
    defer { server.finish() }
    let peer = try #require(client)
    defer { peer.finish() }
    try server.send(80)
    #expect(try peer.receive(wait: 100) == 80)
    try peer.send(0)
    #expect(try server.receive(wait: 100) == 0)
    #expect(!FileManager.default.fileExists(atPath: Channel.path(token)))
}

@Test func sessionLimitRoundTripAndValidation() throws {
    let token = UUID()
    var client: Channel?
    let server = try Channel.listen(token: token, expectedUser: getuid()) {
        client = try Channel.connect(token: token, user: getuid(), pid: getpid())
    }
    defer { server.finish() }
    let peer = try #require(client)
    defer { peer.finish() }
    let old = try LimitRegisters(active: 2, upper: 80, lower: 65)
    let zeros = try LimitRegisters(active: 0, upper: 0, lower: 0)
    #expect(throws: ControlError.invalid) { try server.send(command: .fullOnce) }
    let topUp = Command.fullOnce(expected: old.thresholds)
    try server.send(command: topUp)
    let header = try #require(try peer.receive(wait: 100))
    #expect(try peer.command(startingWith: header) == topUp)
    for keep in [false, true] {
        for original in [zeros, old.disabled, old] {
            let context = LimitContext(expected: old, original: original, keepOnQuit: keep, holdAt: keep ? 93 : nil)
            let command = Command.limit(82, context: context)
            try server.send(command: command)
            let header = try #require(try peer.receive(wait: 100))
            #expect(try peer.command(startingWith: header) == command)
        }
    }
    for invalid: [UInt8] in [
        [0, 0], [80, 78, 0, 0, 1], [1, 80, 78, 0, 0, 0, 0, 0], [2, 80, 80, 0, 0, 0, 0, 0],
        [0, 0, 0, 2, 85, 85, 1, 0], [0, 0, 0, 0, 101, 0, 1, 0], [0, 0, 0, 0, 0, 0, 2, 0],
        [0, 0, 0, 0, 0, 0, 0, 101], [0, 0, 0, 0, 0, 0, 0, 10],
    ] {
        #expect(throws: ControlError.invalid) { _ = try LimitContext(bytes: invalid) }
    }
    let tooLow = LimitContext(expected: old, original: zeros, keepOnQuit: false, holdAt: 79)
    #expect(throws: ControlError.invalid) { try server.send(command: .limit(80, context: tooLow)) }
    #expect(throws: ControlError.invalid) { try server.send(command: .limit(100, context: tooLow)) }
    try server.send(80)
    try server.send(78)
    server.finish()
    #expect(throws: ControlError.connection) { _ = try peer.command(startingWith: 75) }
}

@Test func rejectWrongPeer() {
    let token = UUID()
    #expect(throws: ControlError.connection) {
        _ = try Channel.listen(token: token, expectedUser: getuid()) {
            let client = try Channel.connect(token: token, user: getuid(), pid: getpid() + 1)
            client.finish()
        }
    }
    #expect(!FileManager.default.fileExists(atPath: Channel.path(token)))
}

@Test func channelClosesOnceAndRejectsFurtherIO() throws {
    let token = UUID()
    var client: Channel?
    let server = try Channel.listen(token: token, expectedUser: getuid()) {
        client = try Channel.connect(token: token, user: getuid(), pid: getpid())
    }
    let peer = try #require(client)
    server.finish()
    server.finish()
    #expect(throws: ControlError.connection) { try server.send(80) }
    #expect(throws: ControlError.connection) { try server.receive(wait: 10) }
    #expect(throws: ControlError.connection) { try peer.receive(wait: 100) }
}

@Test func failedLaunchRemovesSocket() {
    let token = UUID()
    #expect(throws: ControlError.cancelled) {
        _ = try Channel.listen(token: token, expectedUser: getuid()) {
            throw ControlError.cancelled
        }
    }
    #expect(!FileManager.default.fileExists(atPath: Channel.path(token)))
}

private func withPeers(_ body: (Channel, Channel) throws -> Void) throws {
    let token = UUID()
    var peer: Channel?
    let app = try Channel.listen(token: token, expectedUser: getuid()) {
        peer = try Channel.connect(token: token, user: getuid(), pid: getpid())
    }
    let helper = try #require(peer)
    defer {
        app.finish()
        helper.finish()
    }
    try body(app, helper)
}

@Test func versionedSessionCarriesCommandsAndConfirmedState() throws {
    try withPeers { app, helper in
        try helper.sendGreeting()
        try app.startClient()
        try helper.checkGreeting()
        let hardware = TestHardware()
        let controller = Controller(hardware, waitForAdapter: {})
        let original = try PowerSettings(reading: hardware).registers
        let now = Date(timeIntervalSinceReferenceDate: 700_000_000.125)
        let context = LimitContext(expected: original, original: original.disabled, keepOnQuit: false)
        for command in [
            Command.batteryHour, .mains, .battery, .mains, .fullOnce(expected: original.thresholds),
            .limit(80, context: context), .cancelFull, .limit(90, context: context), .finish,
        ] {
            try app.send(request: .command(command))
            let request = try #require(try helper.receiveRequest(wait: 100))
            #expect(request == .command(command))
            let result = try controller.perform(command, now: now)
            try helper.send(reply: .success(result))
            let reply = try app.receiveReply()
            #expect(reply == result)
            try reply.verify(command)
        }
        #expect(hardware.values[.active] == 0)
        let energy = PowerRequest.energy(EnergyModeChange(source: .battery, mode: .low))
        try app.send(request: energy)
        #expect(try helper.receiveRequest(wait: 100) == energy)
        try helper.send(reply: .failure(.modeUnsupported))
        #expect(throws: ControlError.modeUnsupported) { _ = try app.receiveReply() }
        try helper.send(reply: .success(.idle))
        #expect(try app.receiveReply() == .idle)
    }
}

@Test func incompatiblePeerCannotReceiveACommand() throws {
    try withPeers { app, helper in
        try helper.send(0xA7)
        try helper.send(99)
        #expect(throws: ControlError.connection) { try app.startClient() }
        #expect(try helper.receive(wait: 1) == nil)
    }
    try withPeers { app, helper in
        try app.send(80)
        #expect(throws: ControlError.connection) { try helper.startHelper() }
    }
}

@Test func invalidOrTruncatedRepliesBreakTheConnection() throws {
    for index in [0, 1, 3, 4, 5, 14] {
        try withPeers { app, helper in
            var bytes = try PowerCommandResult.idle.payload()
            bytes[index] = 9
            try helper.send(0)
            for value in bytes { try helper.send(value) }
            #expect(throws: ControlError.connection) { _ = try app.receiveReply() }
        }
    }
    try withPeers { app, helper in
        try helper.send(0)
        try helper.send(2)
        helper.finish()
        #expect(throws: ControlError.connection) { _ = try app.receiveReply() }
    }
}

@Test func confirmedRecoveryDoesNotRequireUnrelatedReadings() throws {
    let hw = TestHardware()
    let controller = Controller(hw, waitForAdapter: {})
    try controller.apply(.battery)
    hw.values[.upper] = nil
    hw.batteryError = .batteryMissing
    let result = try controller.perform(.mains)
    #expect(result.registers == nil && result.adapterEnabled == true && result.temporary == nil)
    try result.verify(.mains)
    try controller.perform(.finish).verify(.finish)
}
