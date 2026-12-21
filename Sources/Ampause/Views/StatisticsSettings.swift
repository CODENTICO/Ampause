import SwiftUI

struct StatisticsPeriodPicker: View {
    @Bindable var statistics: StatisticsViewModel

    var body: some View {
        Picker(localized("Period"), selection: $statistics.query.period) {
            ForEach(HistoryPeriod.allCases, id: \.self) { period in
                Text(period.title).tag(period).help(period.title)
            }
        }
        .labelsHidden().pickerStyle(.segmented).controlSize(.small).fixedSize()
    }
}

struct StatisticsSettings: View {
    @Bindable var statistics: StatisticsViewModel
    @State private var confirmingClear = false

    var body: some View {
        if statistics.query.period == .custom { StatisticsDatePicker(days: $statistics.query.days) }

        if let recorder = statistics.recorder {
            if recorder.clearFailed {
                failure(localized("Couldn’t clear battery history."), action: localized("Retry Clearing…")) {
                    confirmingClear = true
                }
            }
            if recorder.writeFailed {
                failure(localized("Couldn’t save battery readings."), action: localized("Retry Saving")) {
                    recorder.retryWrites()
                }
            }
        }
        if statistics.readFailed || statistics.preparationFailed {
            failure(localized("Couldn’t access local battery history."), action: localized("Try Again")) {
                statistics.retryRead()
            }
        }
        if let history = statistics.history {
            StatisticsChart(charge: history)
            usage(history.usage)
            batteryHealth(history)
        } else if statistics.loading {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 160)
        }
        SettingsGroup {
            SettingsSwitch(
                icon: "chart.xyaxis.line", title: localized("Record Battery History"),
                explanation: localized(
                    "Readings stay on this Mac until you clear them. Pausing keeps existing history."),
                isOn: Binding(get: { statistics.recording }, set: { statistics.setRecording($0) }))
            Divider()
            HStack {
                Spacer()
                Button(localized("Clear History…"), role: .destructive) { confirmingClear = true }
                    .disabled(statistics.recorder?.clearing == true)
                    .confirmationDialog(
                        localized("Clear all battery history?"), isPresented: $confirmingClear,
                        titleVisibility: .visible
                    ) {
                        Button(localized("Clear History"), role: .destructive, action: statistics.clear)
                        Button(localized("Cancel"), role: .cancel) {}
                    } message: {
                        Text(localized("This permanently deletes all charge and battery health readings."))
                    }
            }
        }
    }

    private func failure(_ message: String, action: String, retry: @escaping () -> Void) -> some View {
        SettingsGroup {
            HStack {
                SettingsCaption(message)
                Spacer()
                Button(action, action: retry).disabled(statistics.recorder?.clearing == true)
            }
        }
    }

    private func usage(_ usage: BatteryUsage) -> some View {
        SettingsGroup(localized("Battery Usage")) {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 14) {
                GridRow {
                    metric(localized("On Battery"), duration(usage.battery))
                    metric(localized("On Power Adapter"), duration(usage.adapter))
                    metric(localized("Charging Sessions"), "\(usage.sessions)")
                }
                GridRow {
                    metric(localized("At Charge Limit"), duration(usage.atLimit))
                    metric(localized("Above 80%"), duration(usage.above80))
                    metric(
                        localized("Avg. Charging Power"), usage.averageWatts.map { BatteryPowerScale.label($0) } ?? "—")
                }
            }
        }
    }

    private func duration(_ seconds: TimeInterval) -> String {
        if seconds > 0 && seconds < 60 { return localized("<1 min") }
        let minutes = Int(seconds / 60)
        if minutes < 60 { return localized("\(minutes) min") }
        if minutes.isMultiple(of: 60) { return localized("\(minutes / 60) hr") }
        return localized("\(minutes / 60) hr \(minutes % 60) min")
    }

    private func batteryHealth(_ history: BatteryHistory) -> some View {
        SettingsGroup(spacing: 12) {
            HStack {
                Text(localized("Battery Health")).font(.system(size: 14, weight: .semibold))
                Spacer()
                Picker(localized("Health Period"), selection: $statistics.query.healthPeriod) {
                    ForEach(HealthPeriod.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden().fixedSize()
            }
            let reports = history.health
            let capacities = reports.compactMap(\.report.capacity)
            let last = reports.last?.report
            HStack(alignment: .top) {
                if capacities.count > 1, let first = capacities.first, let latest = capacities.last {
                    let delta = latest - first
                    metric(localized("Change"), (delta > 0 ? "+" : "") + localized("\(delta) pp"))
                } else {
                    metric(localized("Maximum Capacity"), capacities.last.map { "\($0)%" } ?? "—")
                }
                metric(localized("Cycle Count"), last?.cycles.map(String.init) ?? "—")
                metric(localized("Condition"), last?.condition?.title ?? "—")
            }
            StatisticsChart(health: history)
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.system(size: 16, weight: .semibold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.82)
            SettingsCaption(title)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(value)
    }
}
