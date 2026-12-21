import Foundation
import PowerKit
import PowerSystem
import Testing

@testable import Ampause

// A local peer can disappear while idle or during a request. Neither peer
// authenticates as root or runs the real helper.
@MainActor @Test(arguments: [false, true])
func lostSessionReportedOnceAndNewSessionCanQuit(duringRequest: Bool) async throws {
    let events = ConnectionEvents()
    var losses = 0
    events.onDisconnect = { losses += 1 }
    let drop = DispatchSemaphore(value: 0)
    defer { drop.signal() }
    let session = Session(events: events) { token in
        try Channel.listen(token: token, expectedUser: getuid()) {
            DispatchQueue.global().async {
                do {
                    let peer = try Channel.connect(token: token, user: getuid(), pid: getpid())
                    defer { peer.finish() }
                    try peer.startHelper()
                    guard let request = try peer.receiveRequest(wait: 2000) else {
                        Issue.record("Missing request")
                        return
                    }
                    if request == .command(.mains) {
                        if !duringRequest {
                            try peer.send(reply: .success(.idle))
                            _ = drop.wait(timeout: .now() + 2)
                        }
                        return
                    }
                    try peer.send(reply: .success(.idle))
                    #expect(try peer.receiveRequest(wait: 2000) == .command(.finish))
                    try peer.send(reply: .success(.idle))
                } catch { Issue.record(error) }
            }
        }
    }
    if duringRequest {
        await #expect(throws: ControlError.connection) { try await session.perform(.mains) }
    } else {
        _ = try await session.perform(.mains)
        #expect(losses == 0)
        drop.signal()
    }
    let deadline = ContinuousClock.now.advanced(by: .seconds(2))
    while losses == 0 && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(losses == 1)
    await #expect(throws: ControlError.connection) { try await session.perform(.finish) }
    _ = try await session.perform(.battery)
    _ = try await session.perform(.finish)
    #expect(try await session.perform(.finish) == .idle)
    #expect(losses == 1)
}
