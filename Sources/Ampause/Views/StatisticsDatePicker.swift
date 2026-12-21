import SwiftUI

struct StatisticsDatePicker: View {
    @Binding var days: HistoryDays

    var body: some View {
        HStack(spacing: 8) {
            Button(localized("Previous Period"), systemImage: "chevron.left") {
                days = days.shifted(forward: false)
            }
            .labelStyle(.iconOnly).help(localized("Previous Period"))

            DayButton(label: localized("From"), title: days.title(for: days.first), day: days.first) {
                days = days.starting(on: $0)
            }
            DayButton(label: localized("Through"), title: days.title(for: days.last), day: days.last) {
                days = days.ending(on: $0)
            }

            Button(localized("Next Period"), systemImage: "chevron.right") {
                days = days.shifted(forward: true)
            }
            .labelStyle(.iconOnly).help(localized("Next Period"))
            .disabled(days.last >= Calendar.current.startOfDay(for: Date()))
        }
        .frame(maxWidth: .infinity)
    }

    private struct DayButton: View {
        let label: String
        let title: String
        let day: Date
        let select: @MainActor (Date) -> Void
        @State private var showingCalendar = false

        var body: some View {
            Button {
                showingCalendar.toggle()
            } label: {
                Text(verbatim: "\(label) \(title)").lineLimit(1).frame(minWidth: 112)
            }
            .accessibilityLabel(label)
            .accessibilityValue(title)
            .popover(isPresented: $showingCalendar, arrowEdge: .bottom) {
                StatisticsCalendar(label: label, day: day) { date in
                    select(date)
                    showingCalendar = false
                }
                .padding(12)
            }
        }
    }
}

struct StatisticsCalendar: View {
    let label: String
    let day: Date
    let select: @MainActor (Date) -> Void

    var body: some View {
        DatePicker(
            label,
            selection: Binding(get: { day }, set: { select($0) }),
            in: ...Date(), displayedComponents: .date
        )
        .datePickerStyle(.graphical)
        .labelsHidden()
        .environment(\.locale, Locale(identifier: interfaceLanguage))
        .fixedSize()
    }
}
