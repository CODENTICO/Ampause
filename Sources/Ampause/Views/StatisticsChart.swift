import Charts
import SwiftUI

struct StatisticsChart: View {
    private typealias Metric = StatisticsChartData.Metric
    private typealias Plot = StatisticsChartData.Plot
    private typealias Vertex = StatisticsChartData.Vertex
    private let data: StatisticsChartData
    @State private var selection: Int?
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    init(charge: BatteryHistory) {
        data = StatisticsChartData(charge: charge)
    }

    init(health: BatteryHistory) {
        data = StatisticsChartData(health: health)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(data.plots, id: \.metric) { plot in
                if plot.metric == .capacity {
                    content(plot)
                } else {
                    SettingsGroup(spacing: 10) { content(plot) }
                }
            }
        }
        .onChange(of: data.interval) { selection = nil }
        .environment(\.locale, Locale(identifier: interfaceLanguage))
    }

    private func content(_ plot: Plot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            header(plot)
            chart(plot).frame(height: plot.metric == .capacity ? 114 : (plot.metric == .level ? 146 : 135))
            if plot.metric == .level { legend(showLimit: true) }
            if plot.metric == .flow {
                legend(showLimit: false)
                SettingsCaption(localized("Positive values show charging and negative values show discharging."))
            }
        }
    }

    private var selected: HistoryPoint? {
        guard let selection, data.points.indices.contains(selection) else { return nil }
        return data.points[selection]
    }

    private func header(_ plot: Plot) -> some View {
        let metric = plot.metric
        return HStack(alignment: .firstTextBaseline) {
            Text(metric.title).font(.system(size: 14, weight: .semibold)).layoutPriority(1).accessibilityAddTraits(
                .isHeader)
            Spacer(minLength: 4)
            if !plot.vertices.isEmpty, let point = selected ?? data.points.last(where: { metric.value($0) != nil }) {
                Text(detail(point, metric: metric)).font(.system(size: 12, weight: .medium)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }

    private func detail(_ point: HistoryPoint, metric: Metric) -> String {
        let date = point.time.formatted(
            Date.FormatStyle(
                date: .abbreviated, time: metric == .capacity ? .omitted : .shortened,
                locale: Locale(identifier: interfaceLanguage)))
        let value =
            metric.watts
            ? metric.value(point).map { BatteryPowerScale.label($0, signed: metric == .flow) } ?? "—"
            : "\(point.level)%"
        var parts = [date, value]
        if metric == .level, selected != nil { parts.append(point.source.title) }
        return parts.joined(separator: " · ")
    }

    private func tint(_ color: Color) -> Color {
        guard color != .secondary else { return color }
        let increased = contrast == .increased
        if scheme == .dark {
            return color.mix(with: .white, by: increased ? 0.3 : (color == .indigo ? 0.2 : 0))
        }
        return color.mix(with: .black, by: increased ? 0.34 : (color == .green || color == .orange ? 0.2 : 0.06))
    }

    private func stroke(_ source: ChargeRecord.Source) -> StrokeStyle {
        let dash: [CGFloat] =
            switch source {
            case .charging: [7, 3]
            case .drain: [5, 3, 1, 3]
            case .adapter: [1, 4]
            default: []
            }
        return StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round, dash: differentiate ? dash : [])
    }

    private var limitStroke: StrokeStyle { StrokeStyle(lineWidth: 1.3, dash: [4, 3]) }

    private func swatch(_ color: Color, style: StrokeStyle) -> some View {
        Path { path in
            path.move(to: CGPoint(x: 0, y: 3))
            path.addLine(to: CGPoint(x: 16, y: 3))
        }
        .stroke(color, style: style).frame(width: 16, height: 6).accessibilityHidden(true)
    }

    private func key(_ source: ChargeRecord.Source, _ symbol: String, _ text: String) -> some View {
        HStack(spacing: 4) {
            if differentiate {
                swatch(tint(source.color), style: stroke(source))
            } else {
                Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint(source.color)).accessibilityHidden(true)
            }
            Text(text)
        }
    }

    private var sources: some View {
        Group {
            key(.battery, "battery.50percent", localized("Battery"))
            key(.charging, "bolt.fill", localized("Charging"))
            key(.adapter, "powerplug.fill", localized("Power Adapter"))
        }
    }

    private func otherKeys(showLimit: Bool) -> some View {
        Group {
            key(.drain, "arrow.down.right.circle.fill", localized("AC Drain"))
            if showLimit {
                HStack(spacing: 4) {
                    swatch(.secondary, style: limitStroke)
                    Text(localized("Limit"))
                }
            }
        }
    }

    private func legend(showLimit: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                sources
                otherKeys(showLimit: showLimit)
            }.fixedSize()
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 14) { sources }
                HStack(spacing: 14) { otherKeys(showLimit: showLimit) }
            }
        }
        .font(.callout).lineLimit(1)
    }

    private func label(_ value: Double, watts: Bool) -> String {
        watts ? BatteryPowerScale.label(value) : "\(Int(value))%"
    }

    @ChartContentBuilder private func mark(_ vertex: Vertex, metric: Metric) -> some ChartContent {
        let watts = metric.watts
        let health = metric == .capacity
        let color = tint(metric.color(vertex.source))
        let x = PlottableValue.value("Time", vertex.time)
        let y = PlottableValue.value(watts ? "Watts" : "Percent", vertex.value)
        let title = health || metric == .consumption ? metric.title : vertex.source.title
        if !vertex.isolated {
            LineMark(x: x, y: y, series: .value("Segment", vertex.series))
                .interpolationMethod(health ? .stepEnd : .linear)
                .lineStyle(stroke(metric == .consumption ? .battery : vertex.source))
                .foregroundStyle(color)
                .accessibilityLabel(title)
                .accessibilityValue(label(vertex.value, watts: watts))
        }
        if vertex.isolated || health {
            PointMark(x: x, y: y)
                .symbolSize(health ? 20 : 22).foregroundStyle(color)
                .accessibilityLabel(title)
                .accessibilityValue(label(vertex.value, watts: watts))
        }
    }

    private func chart(_ plot: Plot) -> some View {
        let metric = plot.metric
        let empty = plot.vertices.isEmpty
        let dimmed = empty && contrast != .increased
        let watts = metric.watts
        let ticks = plot.ticks
        let minimum = ticks.first ?? 0
        let maximum = ticks.last ?? 100
        return Chart {
            if metric == .level {
                ForEach(data.limits) { span in
                    RuleMark(
                        xStart: .value("Start", span.start), xEnd: .value("End", span.end),
                        y: .value("Percent", Double(span.level))
                    )
                    .lineStyle(limitStroke).foregroundStyle(Color.secondary)
                    .accessibilityLabel(localized("Charge Limit"))
                    .accessibilityValue("\(span.level)%")
                }
            }
            ForEach(plot.vertices) { vertex in mark(vertex, metric: metric) }
            if !empty, let selected {
                RuleMark(x: .value("Time", selected.time)).foregroundStyle(Color.secondary.opacity(0.6))
                if let value = metric.value(selected) {
                    PointMark(x: .value("Time", selected.time), y: .value(watts ? "Watts" : "Percent", value))
                        .symbolSize(50).foregroundStyle(tint(metric.color(selected.source)))
                }
            }
        }
        .chartLegend(.hidden)
        .accessibilityLabel(metric.title)
        .chartXScale(domain: data.interval.start...data.interval.end, range: .plotDimension(padding: 5))
        .chartYScale(domain: minimum...maximum, range: .plotDimension(padding: 5))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { value in
                AxisGridLine().foregroundStyle(Color.secondary.opacity(dimmed ? 0.18 : 0.35))
                // Midnight after the final selected day is outside the queried dates.
                if let date = value.as(Date.self), date < data.interval.end || data.interval.duration <= 90_000 {
                    let nearStart = date.timeIntervalSince(data.interval.start) < data.interval.duration * 0.09
                    let nearEnd = data.interval.end.timeIntervalSince(date) < data.interval.duration * 0.09
                    let anchor: UnitPoint = nearStart ? .topLeading : (nearEnd ? .topTrailing : .top)
                    AxisValueLabel(centered: false, anchor: anchor) {
                        Text(date, format: axisFormat).fixedSize().opacity(dimmed ? 0.78 : 1)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: ticks) { value in
                let zero = !empty && watts && value.as(Double.self) == 0
                AxisGridLine(stroke: StrokeStyle(lineWidth: zero ? 1 : 0.5))
                    .foregroundStyle(Color.secondary.opacity(zero ? 0.75 : (dimmed ? 0.18 : 0.35)))
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(verbatim: label(number, watts: watts))
                            .frame(width: metric == .capacity ? 32 : 46, alignment: .trailing)
                            .opacity(dimmed ? 0.78 : 1)
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if empty, let frame = proxy.plotFrame {
                    Text(localized("No Data")).foregroundStyle(.secondary)
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background {
                            Color(nsColor: .windowBackgroundColor).overlay(Color.settingsGroupTint(for: scheme))
                        }
                        .position(x: geometry[frame].midX, y: geometry[frame].midY)
                } else if !empty {
                    Color.clear.contentShape(Rectangle()).onContinuousHover { phase in
                        hover(phase, proxy: proxy, geometry: geometry)
                    }
                }
            }
        }
        .focusable(!empty)
        .onKeyPress(.leftArrow) { step(-1) }
        .onKeyPress(.rightArrow) { step(1) }
        .onKeyPress(.escape) {
            guard selection != nil else { return .ignored }
            selection = nil
            return .handled
        }
    }

    private func hover(_ phase: HoverPhase, proxy: ChartProxy, geometry: GeometryProxy) {
        guard case .active(let position) = phase, let plot = proxy.plotFrame,
            geometry[plot].contains(position),
            let time: Date = proxy.value(atX: position.x - geometry[plot].minX)
        else {
            selection = nil
            return
        }
        let next = data.points.indices.min {
            abs(data.points[$0].time.timeIntervalSince(time)) < abs(data.points[$1].time.timeIntervalSince(time))
        }
        let nearby = next.flatMap {
            abs(data.points[$0].time.timeIntervalSince(time)) <= data.interval.duration * 0.035 ? $0 : nil
        }
        if nearby != selection { selection = nearby }
    }

    private func step(_ delta: Int) -> KeyPress.Result {
        guard !data.points.isEmpty else { return .ignored }
        selection = max(0, min(data.points.count - 1, (selection ?? (delta > 0 ? -1 : data.points.count)) + delta))
        return .handled
    }

    private var axisFormat: Date.FormatStyle {
        if data.interval.duration <= 90_000 { return .dateTime.hour().minute() }
        if data.interval.duration < 120 * 86_400 { return .dateTime.day().month(.abbreviated) }
        return .dateTime.month(.abbreviated).year(.twoDigits)
    }
}
