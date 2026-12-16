import Foundation
import PowerKit

/// Only the helper runs the system tool. No executable, flag or argument can
/// be supplied by the UI beyond the six typed source/mode combinations.
package struct EnergyModeWriter {
    private let read: () -> EnergyProfiles
    private let run: ([String]) throws -> Void
    private let wait: () -> Void

    package init() {
        self.init(read: EnergyModeReader.read, run: Self.runPMSet, wait: { Thread.sleep(forTimeInterval: 0.1) })
    }

    init(read: @escaping () -> EnergyProfiles, run: @escaping ([String]) throws -> Void, wait: @escaping () -> Void) {
        self.read = read
        self.run = run
        self.wait = wait
    }

    package func apply(_ change: EnergyModeChange) throws {
        guard let profile = read()[change.source], profile.choices.contains(change.mode)
        else { throw ControlError.modeUnsupported }
        guard profile.selected != change.mode else { return }
        let source = change.source == .battery ? "-b" : "-c"
        let key = profile.choices.contains(.high) ? "powermode" : "lowpowermode"
        try run([source, key, String(change.mode.rawValue)])

        // Preference propagation can finish shortly after pmset exits.
        for attempt in 0...8 {
            if attempt > 0 { wait() }
            if read()[change.source]?.selected == change.mode { return }
        }
        throw ControlError.modeUnconfirmed
    }

    private static func runPMSet(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = arguments
        process.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        do { try process.run() } catch { throw ControlError.modeUnconfirmed }
        guard finished.wait(timeout: .now() + 4) == .success else {
            if process.isRunning { process.terminate() }
            throw ControlError.modeUnconfirmed
        }
        guard process.terminationStatus == 0 else { throw ControlError.modeUnconfirmed }
    }
}
