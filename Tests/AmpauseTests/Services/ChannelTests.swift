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
