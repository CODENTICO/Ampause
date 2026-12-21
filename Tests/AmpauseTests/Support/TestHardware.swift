import Foundation
import PowerKit

@testable import Ampause

// Swift Testing runs cases concurrently. A simulated controller must never
// inherit another case's saved limit, hold level or login migration marker.
private final class TestDefaults: UserDefaults {
    private let domain: String

    init?(domain: String) {
        self.domain = domain
        super.init(suiteName: domain)
    }

    deinit { removePersistentDomain(forName: domain) }
}

extension ChargeViewModel {
    convenience init(testing power: PowerClient) {
        let defaults = TestDefaults(domain: "test." + UUID().uuidString)!
        self.init(
            preferences: PreferencesViewModel(defaults: defaults), loginItem: LoginItemViewModel(defaults: defaults),
            power: power, updates: UpdateViewModel(defaults: defaults))
    }
}

final class TestHardware: Hardware {
    var values: [Register: Int] = [.active: 2, .lower: 78, .upper: 80, .adapter: 0]
    var writes: [Register] = []
    var rejectOnce: Register?
    var ignoreOnce: Register?
    var rawLevel: Int?
    func firmwareCharge() -> Int? { rawLevel }
    var level = 80
    var online = true
    var sourceFollowsAdapter = true
    var charging = false
    var modes: EnergyProfiles = [
        .battery: EnergyProfile(selected: .low, supportsLow: true, supportsHigh: false),
        .adapter: EnergyProfile(selected: .automatic, supportsLow: true, supportsHigh: false),
    ].compactMapValues { $0 }
    var modeWrites: [EnergyModeChange] = []

    func changeMode(_ change: EnergyModeChange) throws {
        guard let profile = modes[change.source], profile.choices.contains(change.mode)
        else { throw ControlError.modeUnsupported }
        modeWrites.append(change)
        modes[change.source] = EnergyProfile(
            selected: change.mode, supportsLow: profile.choices.contains(.low),
            supportsHigh: profile.choices.contains(.high))
    }
    var batteryError: ControlError?
    var controllerError: ControlError?

    func read(_ field: Register) throws -> Int {
        if let controllerError { throw controllerError }
        guard let value = values[field] else { throw ControlError.unsupported }
        return value
    }

    func write(_ value: Int, to field: Register) throws {
        writes.append(field)
        if field == rejectOnce {
            rejectOnce = nil
            throw ControlError.refused
        }
        if field == ignoreOnce {
            ignoreOnce = nil
            return
        }
        values[field] = value
    }

    func battery() throws -> Battery {
        if let batteryError { throw batteryError }
        let onAC = online && (!sourceFollowsAdapter || values[.adapter] != 1)
        return Battery(percent: level, onAC: onAC, charging: charging)
    }
}

extension PowerClient {
    var inputs: PowerInputs {
        get {
            guard case .immediate(let value) = source else { preconditionFailure("Expected a simulated reader") }
            return value
        }
        set { source = .immediate(newValue) }
    }

    static func simulated(_ device: TestHardware) -> Self {
        let controller = Controller(device, waitForAdapter: {})
        return Self(
            source: .immediate(
                PowerInputs(
                    battery: device.battery,
                    settings: { try PowerSettings(reading: device) },
                    telemetry: { nil },
                    timeRemaining: { -1 }, profiles: { device.modes })),
            health: { HealthReport(capacity: 93) },
            modes: EnergyModeClient(read: { device.modes }, set: { try device.changeMode($0) }),
            perform: { try controller.perform($0) }
        )
    }
}
