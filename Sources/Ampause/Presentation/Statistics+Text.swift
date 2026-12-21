import Foundation

extension HistoryDays {
    func title(for day: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        let showYear =
            !calendar.isDate(first, equalTo: now, toGranularity: .year)
            || !calendar.isDate(last, equalTo: now, toGranularity: .year)
        let style = Date.FormatStyle.dateTime.day().month(.wide).locale(Locale(identifier: interfaceLanguage))
        return day.formatted(showYear ? style.year() : style)
    }
}

extension HistoryPeriod {
    var title: String {
        switch self {
        case .day: localized("24 Hours")
        case .week: localized("7 Days")
        case .month: localized("30 Days")
        case .all: localized("All Time")
        case .custom: localized("Custom")
        }
    }
}

extension HealthPeriod {
    var title: String {
        switch self {
        case .selected: localized("Selected Period")
        case .month: localized("1 Month")
        case .halfYear: localized("6 Months")
        case .year: localized("1 Year")
        case .all: localized("All Time")
        }
    }
}

extension HealthReport.Condition {
    var title: String {
        switch self {
        case .normal: localized("Normal")
        case .service: localized("Service Recommended")
        }
    }
}

extension ChargeRecord.Source {
    var title: String {
        switch self {
        case .battery: localized("On Battery")
        case .adapter: localized("Power Adapter")
        case .charging: localized("Charging")
        case .drain: localized("AC Drain")
        }
    }
}
