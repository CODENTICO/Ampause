import Foundation
import Observation
import PowerKit

@MainActor @Observable
final class ReadingsViewModel {
    let health: BatteryHealth
    private let sample: () throws -> PowerSample
    private let battery: () throws -> Battery
    private var monitor = ChargeMonitor()
    private var meter = RuntimeMeter()

    private(set) var current: PowerSample?
    private(set) var errorMessage: String?
    private(set) var runtime: RuntimeEstimate?

    init(power: PowerClient) {
        sample = power.read
        battery = power.battery
        health = BatteryHealth(read: power.capacity)
    }

    var status: ChargeStatus { monitor.status }
    var onAdapter: Bool { current?.onAdapter == true }
    var capacityText: String { health.maximumCapacity.map { "\($0)%" } ?? "—" }
    var powerSourceTitle: String {
        switch status {
        case .drainingOnAC(_, let mixed):
            return mixed ? localized("Adapter + Battery") : localized("Battery (AC attached)")
        case .discharging: return localized("Battery")
        case .adapterPower, .charging: return localized("Power Adapter")
        default: return onAdapter ? localized("Adapter Connected") : localized("Battery")
        }
    }
    var runtimeTitle: String { onAdapter ? localized("If Unplugged") : localized("Time Remaining") }
    var runtimeText: String { runtime?.formatted ?? "—" }
    var isCalculatingRuntime: Bool {
        current != nil && runtime == nil && (meter.collecting || !onAdapter)
    }
    var runtimeHelp: String {
        if let runtime { return runtime.explanation }
        return meter.collecting
            ? localized("Measuring power use. This usually takes about a minute. You can close the panel.")
            : localized("Not enough data to estimate battery life.")
    }

    func didApply(_ command: Command) {
        monitor.didApply(command)
    }

    func resetRuntime() {
        meter = RuntimeMeter()
        runtime = nil
    }

    func refresh(pending: Bool) {
        do {
            // An authorization prompt can outlive the battery. Avoid reading partial
            // controller settings while a write is in progress.
            if pending {
                _ = try battery()
                return
            }
            let value = try sample()
            monitor.update(value.source, settings: value.settings, reading: value.telemetry)
            runtime = value.estimate(using: &meter)
            errorMessage = nil
            current = value
        } catch {
            resetRuntime()
            monitor = ChargeMonitor()
            health.invalidate()
            errorMessage = userMessage(for: error)
            current = nil
        }
    }

    func refreshHealth(force: Bool = false) {
        guard current != nil else { return }
        health.refresh(force: force)
    }
}
