import AppKit
import SwiftUI
import Testing

@testable import Ampause
@testable import PowerKit

@MainActor @Test func settingsNavigationAndSearch() {
    let navigation = SettingsNavigation()
    navigation.back()
    navigation.forward()
    #expect(navigation.page == .general)
    let query = expectedText("  LIMIT charge ", " ЛИМИТ заряда  ")
    #expect(SettingsPage.battery.matches(query))
    #expect(!SettingsPage.energy.matches(query))
    #expect(SettingsPage.general.matches(expectedText("language", "язык")))
    #expect(SettingsPage.statistics.matches(expectedText("cycle count", "число циклов")))
    #expect(SettingsPage.battery.matches(expectedText("cycle count", "число циклов")))
    #expect(SettingsPage.statistics.matches(expectedText("mac power usage", "потребление mac")))
    #expect(!SettingsPage.statistics.showsReadings)
    #expect(SettingsPage.about.matches(expectedText("developer website", "сайт разработчика")))
    #expect(SettingsPage.about.matches(expectedText("warranty disclaimer", "отказ от гарантий")))
    #expect(SettingsPage.about.matches("codentico.tech"))
    #expect(SettingsPage.allCases.allSatisfy { $0.matches($0.title) })
    navigation.search = query
    navigation.select(.battery)
    #expect(navigation.search.isEmpty)
    navigation.select(.help, topic: .limit)
    #expect(navigation.topic == .limit)
    navigation.back()
    #expect(navigation.page == .battery && navigation.topic == nil)
    navigation.forward()
    #expect(navigation.page == .help && navigation.topic == .limit)
    navigation.back()
    navigation.select(.about)
    navigation.forward()
    #expect(navigation.page == .about)
    navigation.search = expectedText("lid closed", "закрытой крышке")
    #expect(SettingsPage.help.matches(navigation.search))
    navigation.select(.help)
    #expect(navigation.topic == .temporary)
    navigation.focusSearch()
    #expect(navigation.searchRequest == 1)
}

@MainActor @Test func settingsSectionsRespectSearchAndNavigation() {
    let navigation = SettingsNavigation()
    navigation.toggle(.information)
    #expect(!navigation.isExpanded(.information))
    #expect(navigation.isExpanded(.settings))
    navigation.search = SettingsPage.help.title
    #expect(navigation.isExpanded(.information))
    navigation.toggle(.information)
    #expect(!navigation.isExpanded(.information))
    navigation.search = SettingsPage.history.title
    #expect(navigation.isExpanded(.information))
    navigation.search = ""
    #expect(!navigation.isExpanded(.information))
    navigation.select(.help, topic: .limit)
    #expect(navigation.isExpanded(.information))
    navigation.toggle(.settings)
    navigation.back()
    #expect(navigation.isExpanded(.settings))
    navigation.toggle(.information)
    navigation.forward()
    #expect(navigation.isExpanded(.information))
    #expect(navigation.topic == .limit)
}

@Test func settingsVersionHistory() throws {
    let ru = VersionEntry.parse(AppResources.history, language: "ru")
    let en = VersionEntry.parse(AppResources.history, language: "en")
    #expect(ru.map(\.id) == en.map(\.id))
    let installed = try #require(AppMetadata.current.version)
    #expect(ru.first?.id == installed.number)
    #expect(ru.map(\.id).suffix(3) == ["1.11.0", "1.9.0", "1.7.7"])
    let update = try #require(ru.first { $0.id == "1.11.0" })
    let english = try #require(en.first { $0.id == "1.11.0" })
    #expect(update.notes.contains("Обновить показания"))
    #expect(update.notes.contains("раз в сутки"))
    #expect(!update.notes.contains("Refresh Readings"))
    #expect(english.notes.contains("Refresh Readings"))
    #expect(english.notes.contains("daily"))
    #expect(!english.notes.contains("Обновить показания"))
    #expect(ru.allSatisfy { !$0.notes.contains("###") && !$0.notes.contains("**") })
    #expect(VersionEntry.parse("## invalid", language: "en").isEmpty)
}

@MainActor @Test func settingsWindowLayout() async throws {
    _ = NSApplication.shared
    let suite = "test." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: suite))
    defer { store.removePersistentDomain(forName: suite) }
    // Pin the displayed clock for reproducible before/after captures.
    let timestamp = ProcessInfo.processInfo.environment["AMPAUSE_SNAPSHOT_TIME"].flatMap(TimeInterval.init)
    let snapshot = Date(timeIntervalSince1970: timestamp ?? 1_800_000_000)
    store.set(snapshot, forKey: "lastUpdateCheck")
    let hw = TestHardware()
    hw.level = 91
    var power = PowerClient.simulated(hw)
    power.health = { HealthReport(capacity: 91, cycles: 235, condition: .normal) }
    power.inputs.telemetry = { PowerReading(updated: Date(), load: nil, batteryMW: 0, adapterMW: 11_000) }
    let preferences = PreferencesViewModel(defaults: store)
    let statistics = try await exampleStatistics(snapshot: snapshot)
    let model = ChargeViewModel(
        preferences: preferences, power: power, updates: UpdateViewModel(defaults: store),
        statistics: statistics)
    model.refreshAll()
    await model.readings.health.waitForRefresh()
    #expect(model.panel.restartHint(for: nil)?.contains("78%") == true)
    #expect(model.panel.restartHint(for: 74)?.contains("72%") == true)
    #expect(model.panel.restartHint(for: 100) == localized("Charge to 100% without a limit"))
    let window = SettingsWindow(model: model)
    defer { window.close() }
    let host = try #require(window.contentView)
    let frame = try #require(host.superview)
    #expect(window.toolbar == nil)
    #expect(window.titleVisibility == .visible)
    #expect(window.title == expectedText("Ampause Settings", "Настройки Ampause"))
    #expect(host.bounds.width >= window.contentMinSize.width)
    for dark in [false, true] {
        preferences.theme = dark ? .dark : .light
        window.appearance = preferences.theme.appearance
        var renders: Set<Data> = []
        for page in SettingsPage.allCases {
            // Fit all three charts and both legends in the README preview.
            let size = page == .statistics ? NSSize(width: 1024, height: 780) : NSSize(width: 786, height: 592)
            window.setContentSize(size)
            window.navigation.select(page, topic: page == .help ? .full : nil)
            try await Task.sleep(for: .milliseconds(35))
            host.needsLayout = true
            host.layoutSubtreeIfNeeded()
            frame.layoutSubtreeIfNeeded()
            let bitmap = try #require(frame.bitmapImageRepForCachingDisplay(in: frame.bounds))
            frame.cacheDisplay(in: frame.bounds, to: bitmap)
            let standard = try #require(bitmap.converting(to: .sRGB, renderingIntent: .default))
            let data = try #require(standard.representation(using: .png, properties: [:]))
            #expect(data.count > 10_000)
            #expect(renders.insert(data).inserted)
            let name = "\(interfaceLanguage)-settings-\(page.rawValue)\(dark ? "-dark" : "").png"
            try data.write(to: URL(fileURLWithPath: ".build/\(name)"))
        }
    }
    #expect(hw.writes.isEmpty)
    #expect(hw.modeWrites.isEmpty)
    #expect(!model.busy && model.draft == nil)
}

@MainActor private func exampleStatistics(store: BatteryHistoryStore = BatteryHistoryStore(), snapshot: Date? = nil)
    async throws
    -> StatisticsViewModel
{
    let now = snapshot ?? Date()
    if snapshot != nil {
        try await continuousDay(in: store, ending: now)
    } else {
        try await dayWithGaps(in: store, ending: now)
    }
    for i in 0...28 {
        try await store.save(
            HealthRecord(
                time: now.addingTimeInterval(-Double(i) * 86_400 - 3600),
                report: HealthReport(capacity: i < 12 ? 94 : 95, cycles: 128 - i / 3, condition: .normal)))
    }
    let statistics = StatisticsViewModel(store: store)
    statistics.query.healthPeriod = .month
    statistics.setVisible(true)
    if let snapshot { statistics.reload(now: snapshot) }
    await statistics.waitForRefresh()
    if snapshot != nil {
        let points = try #require(statistics.history?.points)
        #expect(points.count == 288)
        #expect(points.allSatisfy { !$0.startsSegment && $0.watts != nil && $0.systemWatts != nil })
    }
    return statistics
}

// Synthetic five-minute samples for the documentation. The gap and peak
// fixtures below still exercise the chart's handling of incomplete data.
private func continuousDay(in store: BatteryHistoryStore, ending now: Date) async throws {
    let phases: [(end: Int, level: Int, mode: ChargeRecord.Source)] = [
        (24, 64, .battery), (49, 32, .battery), (67, 88, .charging),
        (74, 80, .drain), (153, 80, .adapter), (172, 65, .battery),
        (203, 28, .battery), (221, 80, .charging), (246, 80, .adapter),
        (277, 49, .battery), (288, 76, .charging),
    ]
    var start = 0
    var initial = 78
    for phase in phases {
        for i in start..<phase.end {
            let time = now.addingTimeInterval(Double(i - 288) * 300)
            let progress = Double(i - start) / Double(phase.end - start)
            let level = initial + Int((Double(phase.level - initial) * progress).rounded())
            let x = Double(i)
            let noise = 1100 * sin(x * 1.93) + 620 * sin(x * 0.83)
            let load = 7600 + 4200 * sin(x / 8) * sin(x / 8) + 2200 * sin(x / 3) + noise
            let spike = (i % 37 == 12 ? 8800 : 0) + (i % 23 == 7 ? 5100 : 0)
            let system = (85..<145).contains(i) ? 3700 + Int(noise / 2) : Int(load) + spike
            let power: Int
            switch phase.mode {
            case .adapter: power = 0
            case .drain: power = -9200 + Int(noise)
            case .battery: power = -system
            case .charging: power = Int(34_000 - 17_000 * progress * progress + noise)
            }
            try await store.save(
                ChargeRecord(
                    time: time, level: level, source: phase.mode, milliwatts: power,
                    systemMW: system, limit: i < 67 ? 90 : 80))
        }
        start = phase.end
        initial = phase.level
    }
}

private func dayWithGaps(in store: BatteryHistoryStore, ending now: Date) async throws {
    for i in 0...287 {
        let time = now.addingTimeInterval(Double(i - 288) * 300)
        let sample: (Int, ChargeRecord.Source)
        switch i {
        case 0..<24: sample = (72 - i / 2, .battery)
        case 24..<60: sample = (60 - (i - 24), .battery)
        case 60..<84: sample = (24 + (i - 60) * 56 / 24, .charging)
        case 84..<90: sample = (82 - (i - 84) / 2, .drain)
        case 90..<140: sample = (80, .adapter)
        case 140..<185: continue
        case 185..<242: sample = (80 - (i - 185) * 2 / 3, .battery)
        case 242..<260: sample = (42 + (i - 242) * 38 / 18, .charging)
        default: sample = (80, .adapter)
        }
        let power: Int? =
            switch sample.1 {
            case .adapter: 0
            case .charging: i == 64 ? 100_000 : 34_000 - (i % 19) * 950
            case .drain: -5000 - i % 4 * 1200
            case .battery: i == 44 ? -25_000 : -8000 - i % 7 * 780
            }
        let system =
            sample.1 == .battery ? -(power ?? 0) : 9000 + Int(12000 * abs(sin(Double(i) / 10))) + (i % 5) * 1120
        try await store.save(
            ChargeRecord(
                time: time, level: sample.0, source: sample.1,
                milliwatts: i == 30 ? nil : power, systemMW: system, limit: 80))
    }
}

@MainActor @Test func statisticsNativeCalendar() async throws {
    _ = NSApplication.shared
    let calendar = Calendar.current
    let statistics = StatisticsViewModel()
    let today = calendar.startOfDay(for: Date())
    let first = try #require(calendar.date(byAdding: .month, value: -1, to: today))
    let selection = HistoryDays(first, through: today)
    statistics.query = HistoryQuery(period: .custom, days: selection)
    let view = NSHostingView(
        rootView: StatisticsCalendar(label: localized("From"), day: first) {
            statistics.query.days = statistics.query.days.starting(on: $0)
        })
    let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = view
    window.setContentSize(view.fittingSize)
    view.layoutSubtreeIfNeeded()
    func calendarView(in owner: NSView) -> NSDatePicker? {
        if let picker = owner as? NSDatePicker { return picker }
        return owner.subviews.compactMap { calendarView(in: $0) }.first
    }
    let picker = try #require(calendarView(in: view))
    #expect(picker.datePickerMode == .single)
    #expect(picker.datePickerStyle == .clockAndCalendar)
    #expect(picker.datePickerElements == .yearMonthDay)
    #expect(picker.bounds.width > 100 && picker.bounds.height > 100)
    #expect(picker.dateValue == first)
    #expect(picker.maxDate.map(calendar.isDateInToday) == true)
    view.rootView.select(today)
    #expect(statistics.query.days == HistoryDays(today))
}

@MainActor @Test func statisticsPeriodsAndLayout() async throws {
    _ = NSApplication.shared
    let store = BatteryHistoryStore()
    let statistics = try await exampleStatistics(store: store)
    let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
    let controller = NSHostingController(
        rootView:
            VStack(alignment: .leading, spacing: 19) {
                HStack {
                    Text(localized("Statistics")).font(.system(size: 18, weight: .bold)).fixedSize()
                    Spacer()
                    StatisticsPeriodPicker(statistics: statistics)
                }
                StatisticsSettings(statistics: statistics)
            }
            .padding(21).fixedSize(horizontal: false, vertical: true).background(Color(nsColor: .windowBackgroundColor))
    )
    controller.sizingOptions = []
    let view = controller.view
    window.contentView = view
    var populatedHeight: CGFloat?
    for (name, width, dark) in [
        ("overview", 574, false), ("contrast", 508, true), ("single", 508, true), ("range", 508, false),
        ("year-boundary", 508, false), ("empty", 508, true), ("five-days", 508, false), ("first-reading", 508, false),
    ] {
        if name == "single" { statistics.query.period = .custom }
        if name == "range" {
            statistics.query.days = HistoryDays(Date().addingTimeInterval(-15 * 86_400), through: Date())
        }
        if name == "year-boundary" {
            let calendar = Calendar(identifier: .gregorian)
            let first = try #require(calendar.date(from: DateComponents(year: 2020, month: 9, day: 20)))
            let last = try #require(calendar.date(from: DateComponents(year: 2021, month: 9, day: 30)))
            let days = HistoryDays(first, through: last)
            #expect(days.title(for: first).contains("2020") && days.title(for: last).contains("2021"))
            statistics.query.days = days
        }
        if name == "empty" {
            statistics.query.days = HistoryDays(Date(timeIntervalSince1970: 0))
        }
        if name == "five-days" {
            let calendar = Calendar(identifier: .gregorian)
            let first = try #require(calendar.date(from: DateComponents(year: 2020, month: 12, day: 10)))
            let last = try #require(calendar.date(from: DateComponents(year: 2020, month: 12, day: 14)))
            statistics.query.days = HistoryDays(first, through: last)
        }
        if name == "first-reading" {
            let day = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_600_000_000))
            let time = day.addingTimeInterval(7200)
            try await store.save(ChargeRecord(time: time, level: 82, source: .adapter, milliwatts: 0, limit: 80))
            try await store.save(
                HealthRecord(time: time, report: HealthReport(capacity: 91, cycles: 235, condition: .normal)))
            statistics.query.days = HistoryDays(day)
        }
        await statistics.waitForRefresh()
        if statistics.query.period == .custom { #expect(statistics.query.healthPeriod == .selected) }
        if name == "empty" { #expect(statistics.history?.points.isEmpty == true) }
        if name == "range" { #expect((statistics.history?.health.count ?? 0) >= 15) }
        if name == "first-reading" {
            let history = try #require(statistics.history)
            #expect(history.points.count == 1 && history.points.first?.watts == 0)
            #expect(history.usage.battery == 0 && history.usage.adapter == 0)
            #expect(history.usage.sessions == 0 && history.usage.averageWatts == nil)
        }
        window.appearance = NSAppearance(
            named: name == "contrast" ? .accessibilityHighContrastDarkAqua : (dark ? .darkAqua : .aqua))
        let size = controller.sizeThatFits(in: NSSize(width: width, height: 1600))
        if name == "range" { populatedHeight = size.height }
        if name == "empty" || name == "first-reading" {
            // Neither the usage block nor the health metrics should disappear before the second reading.
            let expected = try #require(populatedHeight)
            #expect(abs(expected - size.height) < 25)
        }
        window.setContentSize(NSSize(width: CGFloat(width), height: ceil(size.height)))
        try await Task.sleep(for: .milliseconds(50))
        view.layoutSubtreeIfNeeded()
        #expect(size.width <= CGFloat(width))
        #expect(size.height <= 1600)
        #expect(view.bounds.width == CGFloat(width))
        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let standard = try #require(bitmap.converting(to: .sRGB, renderingIntent: .default))
        let png = try #require(standard.representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: ".build/\(interfaceLanguage)-statistics-\(name).png"))
    }
}
