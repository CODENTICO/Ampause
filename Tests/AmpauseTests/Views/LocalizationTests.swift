import AppKit
import PowerKit
import Testing

@testable import Ampause

func expectedText(_ english: String, _ russian: String) -> String {
    interfaceLanguage == "ru" ? russian : english
}

@Test func localizedTablesMatch() throws {
    func strings(_ language: String) throws -> [String: String] {
        let url = try #require(localizationBundle.resourceURL)
            .appendingPathComponent("\(language).lproj/Localizable.strings")
        let data = try Data(contentsOf: url)
        let table = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try #require(table as? [String: String])
    }

    let en = try strings("en")
    let ru = try strings("ru")
    #expect(Set(en.keys) == Set(ru.keys))
    for (key, value) in en {
        let translation = try #require(ru[key])
        #expect(!translation.isEmpty)
        let placeholders = /%(?:lld|@|%)/
        #expect(value.matches(of: placeholders).map(\.output) == translation.matches(of: placeholders).map(\.output))
    }
}

@Test func menuAndPowerMessages() {
    #expect(
        ControlError.batteryUnconfirmed.message
            == expectedText(
                "Couldn’t confirm the switch to battery power. The adapter was re-enabled.",
                "Переход на аккумулятор не подтверждён. Адаптер снова включён."))
    #expect(DisplayTheme.system.title == expectedText("System", "Как в системе"))
    #expect(localized("Quit Ampause") == expectedText("Quit Ampause", "Завершить Ampause"))
    #expect(localized("Set to \(85)%") == expectedText("Set to 85%", "Установить 85%"))
    #expect(
        localized("Show Charge Indicator in Color")
            == expectedText("Show Charge Indicator in Color", "Цветная индикация зарядки"))
    #expect(localized("Charge to 100%") == expectedText("Charge to 100%", "Зарядить до 100%"))
    #expect(
        localized("Switches back at \("14:30") or at \(PowerPolicy.adapterRecoveryLevel)% charge.")
            == expectedText("Switches back at 14:30 or at 20% charge.", "Автоматически в 14:30 или при 20%."))
    let forecast = RuntimeEstimate(minutes: 27, averageWatts: 10.5, interval: 180)
    #expect(forecast.formatted == expectedText("≈ 27 min", "≈ 27 мин"))
    #expect(forecast.explanation.contains(10.5.formatted(.number.precision(.fractionLength(1)))))
    #expect(forecast.explanation.contains(expectedText("3 min", "3 мин")))
}

@Test func powerTextAndLimitOptionsFollowTheControllerPolicy() throws {
    let threshold = "\(PowerPolicy.adapterRecoveryLevel)%"
    let example = try #require(try Thresholds.limit(80))
    let panel = ChargePanelState(
        sample: nil, busy: false, paused: nil, resumeAt: nil, draft: nil, limit: ChargePanelState.noLimit)
    for text in [panel.adapterHint, panel.batteryModeHint, HelpTopic.temporary.answer, ControlError.low.message] {
        #expect(text.contains(threshold))
        #expect(!text.contains("%lld"))
    }
    let answer = HelpTopic.limit.answer
    for percent in [PowerPolicy.limitRange.lowerBound, PowerPolicy.noLimit - 1, example.upper, example.lower] {
        #expect(answer.contains("\(percent)%"))
    }
    #expect(answer.contains(expectedText("Choose a limit", "Выберите лимит")))
    #expect(ChargePanelState.presets.allSatisfy(PowerPolicy.limitRange.contains))
    #expect(ChargePanelState.presets(including: 80) == ChargePanelState.presets)
    #expect(ChargePanelState.presets(including: 83) == [60, 70, 80, 83, 90, 100])
    #expect(ChargePanelState.limitLabel(PowerPolicy.noLimit) == localized("No Limit"))
    #expect(ChargePanelState.confirmationLabel(PowerPolicy.noLimit) == localized("Remove Limit"))
}

// Run in a separate test process because the language is shared by all windows.
@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["AMPAUSE_TEST_LANGUAGE"] == "1"))
func switchingLanguagesRelocalizesExistingState() throws {
    _ = NSApplication.shared
    let languages = LanguageSettings.shared
    let previous = languages.selection
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    defer {
        languages.selection = previous
        NSStatusBar.system.removeStatusItem(item)
    }
    let button = try #require(item.button)
    let menu = MenuBarButton(button)
    let state = MenuBarState(level: 52, showPercentage: true, indicator: .charging)
    languages.selection = .english
    let hardware = TestHardware()
    hardware.batteryError = .batteryMissing
    let model = ChargeViewModel(testing: .simulated(hardware))
    model.refresh()
    menu.display(state)
    #expect(button.toolTip?.contains("Charging") == true)
    #expect(model.readings.errorMessage == "No battery detected.")
    languages.selection = .russian
    menu.display(state)
    #expect(button.toolTip?.contains("Заряжается") == true)
    #expect(model.readings.errorMessage == "Аккумулятор не обнаружен.")
}
