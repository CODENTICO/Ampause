import PowerKit

@MainActor
func diagnose(power: PowerClient = .live()) throws {
    let sample = try power.read()
    let source = sample.source
    let state = sample.settings
    var meter = RuntimeMeter()
    let estimate = sample.estimate(using: &meter)
    var monitor = ChargeMonitor()
    monitor.update(source, settings: state, reading: sample.telemetry)
    let runtime = estimate?.formatted ?? (meter.collecting ? "collecting" : "unavailable")
    let modes = power.modes.read()
    for source in EnergySource.allCases {
        if let profile = modes[source] {
            print(
                "Energy source=\(source) selected=\(profile.selected) choices=\(profile.choices.map(String.init(describing:)))"
            )
        }
    }
    print("Health=\(power.capacity().map(String.init) ?? "unavailable") Runtime=\(runtime)")
    print("Charge=\(source.percent) AC=\(source.onAC) charging=\(source.charging) adapter=\(state.adapterEnabled)")
    print("Limit=\(state.limit) lower=\(state.thresholds?.lower ?? 0)")
    print("Status=\(monitor.status.title)")
}
