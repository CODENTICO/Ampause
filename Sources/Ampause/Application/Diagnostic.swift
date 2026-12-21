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
    let saved = PreferencesViewModel().savedLimit
    let requested = saved?.applied == state.thresholds ? saved?.target.upper : nil
    print("Limit=\(requested ?? state.limit) lower=\(state.thresholds?.lower ?? 0)")
    if let level = state.firmwareCharge { print("FirmwareCharge=\(level)") }
    if let sample = sample.telemetry {
        let input = sample.adapterMW.map(String.init) ?? "unavailable"
        let battery = sample.batteryMW.map(String.init) ?? "unavailable"
        print("Power adapterMW=\(input) batteryMW=\(battery) updated=\(Int(sample.updated.timeIntervalSince1970))")
    }
    let raw = state.registers
    print("SMC bfF0=\(raw.active) bfD0=\(raw.upper) bfE0=\(raw.lower)")
    print("Status=\(monitor.status.title)")
}
