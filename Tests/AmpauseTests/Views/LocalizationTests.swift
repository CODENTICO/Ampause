import Foundation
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
        localized("Switches back at \("14:30") or at 20% charge.")
            == expectedText("Switches back at 14:30 or at 20% charge.", "Автоматически в 14:30 или при 20%."))
    let forecast = RuntimeEstimate(minutes: 27, averageWatts: 10.5, interval: 180)
    #expect(forecast.formatted == expectedText("≈ 27 min", "≈ 27 мин"))
    #expect(forecast.explanation.contains(10.5.formatted(.number.precision(.fractionLength(1)))))
    #expect(forecast.explanation.contains(expectedText("3 min", "3 мин")))
}
