import Foundation
import PowerKit
import PowerSystem

func run() throws {
    let args = CommandLine.arguments
    guard geteuid() == 0, args.count == 4, let token = UUID(uuidString: args[1]),
        let uid = uid_t(args[2]), uid != 0, let pid = pid_t(args[3]), pid > 1
    else { throw ControlError.invalid }
    let channel = try Channel.connect(token: token, user: uid, pid: pid)
    defer { channel.finish() }
    try channel.startHelper()
    let controller = Controller(try MacHardware())
    let modes = EnergyModeWriter()
    defer {
        for _ in 0..<3 {
            do {
                try controller.monitor(exiting: true)
                break
            } catch { usleep(150_000) }
        }
    }
    while true {
        guard let request = try channel.receiveRequest(wait: controller.needsMonitoring ? 15_000 : -1) else {
            try autoreleasepool { try controller.monitor() }
            continue
        }
        let reply: Result<PowerCommandResult, ControlError>
        do {
            reply = .success(
                try autoreleasepool {
                    switch request {
                    case .command(let command): return try controller.perform(command)
                    case .energy(let change):
                        try controller.monitor()
                        _ = try Battery.read()
                        try modes.apply(change)
                        return .idle
                    }
                })
        } catch { reply = .failure(error as? ControlError ?? .unavailable) }
        try channel.send(reply: reply)
    }
}

do { try run() } catch { exit(1) }
