import SwiftUI
import Charts

/// A vertical bar whose data end has a 4 pt radius and whose baseline end stays square.
/// Swift Charts rounds every corner, so a second, half-height square bar covers the base.
/// Explicit `yStart`/`yEnd` stop the two marks from stacking.
struct DataEndBar<X: Plottable>: ChartContent {
    let x: PlottableValue<X>
    let value: Double
    var width: MarkDimension = .automatic
    var color: Color = ChartPalette.series1
    var label = "Revenue"

    var body: some ChartContent {
        BarMark(x: x, yStart: .value("Base", 0.0), yEnd: .value(label, value), width: width)
            .foregroundStyle(color)
            .cornerRadius(4)
        BarMark(x: x, yStart: .value("Base", 0.0), yEnd: .value(label, value / 2), width: width)
            .foregroundStyle(color)
    }
}

enum ChartAxes {
    /// Hairline grid and compact currency labels, shared by every revenue chart.
    static func money(_ currency: String, desiredCount: Int = 4) -> some AxisContent {
        AxisMarks(position: .leading, values: .automatic(desiredCount: desiredCount)) { value in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(ChartPalette.grid)
            AxisValueLabel {
                if let amount = value.as(Double.self) { Text(amount.compactMoney(currency)) }
            }
        }
    }

    /// Hairline grid with plain number labels.
    static func count(desiredCount: Int = 4) -> some AxisContent {
        AxisMarks(position: .leading, values: .automatic(desiredCount: desiredCount)) { _ in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(ChartPalette.grid)
            AxisValueLabel()
        }
    }
}

/// The tooltip shown above a selected bar or point.
struct ChartTooltip: View {
    let title: String
    let value: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.caption.weight(.bold)).monospacedDigit()
            if let detail { Text(detail).font(.caption2).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(ChartPalette.grid))
        .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
    }
}
