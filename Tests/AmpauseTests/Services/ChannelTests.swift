import Foundation
import PowerKit
import PowerSystem
import Testing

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
