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
    let controller = Controller(try MacHardware())
    let modes = EnergyModeWriter()
    defer {
        if controller.needsMonitoring {
            for _ in 0..<3 {
                do {
                    try controller.monitor(exiting: true)
                    break
                } catch { usleep(150_000) }
            }
        }
    }
    while true {
        let byte = try channel.receive(wait: controller.needsMonitoring ? 15_000 : -1)
        do {
            try autoreleasepool {
                if let byte {
                    if let command = Command(byte: byte) {
                        try controller.apply(command)
                    } else if let change = EnergyModeChange(byte: byte) {
                        try controller.monitor()
                        _ = try Battery.read()
                        try modes.apply(change)
                    } else {
                        try controller.monitor()
                        throw ControlError.invalid
                    }
                    try channel.send(0)
                } else {
                    try controller.monitor()
                }
            }
        } catch {
            if byte == nil { throw error }
            let reason = error as? ControlError ?? .unavailable
            try channel.send(reason.rawValue)
        }
    }
}

do { try run() } catch { exit(1) }
