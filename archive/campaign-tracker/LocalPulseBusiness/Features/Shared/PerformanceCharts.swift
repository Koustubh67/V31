import SwiftUI
import Charts

/// Running total of what a campaign has earned, against a dashed line at the investment.
/// Where the area crosses the line, the campaign has paid for itself. Drag to read any day.
struct PaybackChart: View {
    let points: [PerformanceSeries.DayPoint]
    let investment: Double
    let currency: String
    /// "Profit" or "Revenue": what the running total adds up.
    let measure: String

    @State private var selectedDate: Date?

    private var selected: PerformanceSeries.DayPoint? {
        guard let selectedDate else { return nil }
        let calendar = Calendar.current
        return points.first { calendar.isDate($0.date, inSameDayAs: selectedDate) }
    }

    private var yMax: Double {
        max(investment, points.map(\.cumulativeEarned).max() ?? 0, 1) * 1.12
    }

    var body: some View {
        Chart {
            ForEach(points) { point in
                AreaMark(x: .value("Day", point.date, unit: .day), y: .value(measure, point.cumulativeEarned))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(LinearGradient(colors: [ChartPalette.series1.opacity(0.28), ChartPalette.series1.opacity(0.02)],
                                                    startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Day", point.date, unit: .day), y: .value(measure, point.cumulativeEarned))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(ChartPalette.series1)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            if investment > 0 {
                RuleMark(y: .value("Investment", investment))
                    .foregroundStyle(Color.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .annotation(position: .bottom, alignment: .trailing, spacing: 4) {
                        Text("Investment \(investment.money(currency))")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
            }
            if let selected {
                RuleMark(x: .value("Day", selected.date, unit: .day))
                    .foregroundStyle(Color.secondary.opacity(0.4))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(position: .top, spacing: 6, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        ChartTooltip(title: selected.date.formatted(.dateTime.day().month(.abbreviated)), lines: [
                            ("\(measure) so far", selected.cumulativeEarned.money(currency)),
                            ("That day", selected.revenue.money(currency)),
                        ])
                    }
                PointMark(x: .value("Day", selected.date, unit: .day), y: .value(measure, selected.cumulativeEarned))
                    .symbolSize(90)
                    .foregroundStyle(ChartPalette.series1)
            }
        }
        .chartYScale(domain: 0...yMax)
        .chartXScale(range: .plotDimension(startPadding: 4, endPadding: 18))
        .chartXSelection(value: $selectedDate)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(ChartPalette.grid)
                AxisValueLabel {
                    if let amount = value.as(Double.self) { Text(amount.compactMoney(currency)) }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
            }
        }
        .frame(height: 210)
        .sensoryFeedback(.selection, trigger: selected?.date)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        guard let last = points.last else { return "No sales yet" }
        var text = "\(measure) so far \(last.cumulativeEarned.money(currency))"
        if investment > 0 { text += " against an investment of \(investment.money(currency))" }
        return text
    }
}

/// Revenue per day as columns, one hue. Drag to read any day.
struct DailyRevenueChart: View {
    let points: [PerformanceSeries.DayPoint]
    let currency: String

    @State private var selectedDate: Date?

    private var selected: PerformanceSeries.DayPoint? {
        guard let selectedDate else { return nil }
        let calendar = Calendar.current
        return points.first { calendar.isDate($0.date, inSameDayAs: selectedDate) }
    }

    var body: some View {
        Chart {
            ForEach(points) { point in
                BarMark(x: .value("Day", point.date, unit: .day), y: .value("Revenue", point.revenue), width: .ratio(0.7))
                    .foregroundStyle(selected == nil || selected?.date == point.date
                                     ? ChartPalette.series1 : ChartPalette.series1.opacity(0.35))
                    .cornerRadius(4)
            }
            if let selected {
                RuleMark(x: .value("Day", selected.date, unit: .day))
                    .foregroundStyle(.clear)
                    .annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        ChartTooltip(title: selected.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)), lines: [
                            ("Revenue", selected.revenue.money(currency)),
                            ("Units", "\(selected.units)"),
                        ])
                    }
            }
        }
        .chartXScale(range: .plotDimension(startPadding: 4, endPadding: 18))
        .chartXSelection(value: $selectedDate)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(ChartPalette.grid)
                AxisValueLabel {
                    if let amount = value.as(Double.self) { Text(amount.compactMoney(currency)) }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
            }
        }
        .frame(height: 170)
        .sensoryFeedback(.selection, trigger: selected?.date)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Revenue per day. Total \(points.reduce(0) { $0 + $1.revenue }.money(currency)) over \(points.count) days.")
    }
}

struct ChartTooltip: View {
    let title: String
    let lines: [(String, String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold))
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                HStack(spacing: 10) {
                    Text(line.0).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Text(line.1).fontWeight(.semibold).monospacedDigit()
                }
                .font(.caption)
            }
        }
        .padding(10)
        .frame(minWidth: 150)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1) }
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    }
}

/// Ranked bars, one per product: name, units, average price and revenue.
struct ProductBreakdown: View {
    let products: [PerformanceSeries.ProductPoint]
    let currency: String

    var body: some View {
        let top = products.map(\.revenue).max() ?? 1
        VStack(spacing: 16) {
            ForEach(products) { product in
                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(product.name)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(product.revenue.money(currency))
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            .monospacedDigit()
                    }
                    MeterBar(value: top > 0 ? product.revenue / top : 0, tint: ChartPalette.series1, height: 6)
                    Text("\(product.units) sold · avg \(product.averagePrice.money(currency))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(product.name): \(product.revenue.money(currency)), \(product.units) sold, average price \(product.averagePrice.money(currency))")
            }
        }
    }
}
