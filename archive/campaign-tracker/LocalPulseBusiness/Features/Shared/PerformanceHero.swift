import SwiftUI

/// The headline card: ROI as the hero number, how much of the investment has been earned back,
/// and invested / revenue / units underneath. Used for one campaign and for all of them.
struct PerformanceHero<Header: View>: View {
    let performance: Performance
    let currency: String
    @ViewBuilder var header: Header

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header
            headline
            payback
            figures
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .background { HeroBackground() }
        .shadow(color: Color(rgb: 0x2F2A8C).opacity(0.28), radius: 22, y: 12)
    }

    // MARK: Hero number

    @ViewBuilder
    private var headline: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(headlineTitle)
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .kerning(0.8)
                .foregroundStyle(.white.opacity(0.7))
            Text(headlineValue)
                .font(.system(size: 54, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .accessibilityIdentifier("hero-value")
            headlineCaption
                .font(.subheadline.weight(.medium))
        }
        .accessibilityElement(children: .combine)
    }

    private var headlineTitle: String {
        if performance.investment == 0 { return "Revenue" }
        return performance.isProfitBased ? "Return on investment" : "Return on investment · on revenue"
    }

    private var headlineValue: String {
        if performance.investment == 0 { return performance.revenue.money(currency) }
        guard performance.hasSales, let roi = performance.roi else { return "—" }
        return roi.signedPercent
    }

    @ViewBuilder
    private var headlineCaption: some View {
        if !performance.hasSales {
            Text("Record a sale to see how it's doing")
                .foregroundStyle(.white.opacity(0.75))
        } else if let net = performance.netProfit {
            HStack(spacing: 4) {
                GainLabel(value: net, currency: currency, onHero: true)
                Text(net >= 0 ? "profit after costs" : "loss after costs")
                    .foregroundStyle(.white.opacity(0.75))
            }
        } else if performance.investment > 0 {
            let after = performance.revenueAfterInvestment
            HStack(spacing: 4) {
                GainLabel(value: after, currency: currency, onHero: true)
                Text(after >= 0 ? "more than you invested" : "still to earn back")
                    .foregroundStyle(.white.opacity(0.75))
            }
        } else {
            Text("No investment entered")
                .foregroundStyle(.white.opacity(0.75))
        }
    }

    // MARK: Payback meter

    @ViewBuilder
    private var payback: some View {
        if let payback = performance.payback {
            VStack(alignment: .leading, spacing: 8) {
                MeterBar(value: payback, tint: performance.isPaidBack ? Theme.heroGain : .white,
                         track: .white.opacity(0.16), height: 10)
                HStack {
                    if performance.isPaidBack {
                        Label("Investment paid back", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Theme.heroGain)
                    } else {
                        Text("Earned back \(min(payback, 1).percentText) of \(performance.investment.money(currency))")
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer(minLength: 6)
                    if let multiple = performance.revenueMultiple, performance.hasSales {
                        Text("Sales \(multiple.multipleText) investment")
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
                .font(.caption.weight(.semibold))
            }
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: Figures

    private var figures: some View {
        HStack(alignment: .top, spacing: 0) {
            figure("Invested", performance.investment.money(currency))
            divider
            figure("Revenue", performance.revenue.money(currency))
            divider
            figure("Units sold", performance.units.formatted())
        }
        .padding(.vertical, 14)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var divider: some View {
        Rectangle().fill(.white.opacity(0.14)).frame(width: 1, height: 34)
    }

    private func figure(_ title: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            Text(title)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6)
        .accessibilityElement(children: .combine)
    }
}

/// The detailed numbers under the hero, two per row.
struct PerformanceGrid: View {
    let performance: Performance
    let currency: String
    /// Days the campaign has run, for "per day" figures. Nil for all campaigns together.
    var daysRunning: Int?

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            MetricTile(title: "Avg selling price", value: performance.averageSellingPrice?.money(currency) ?? "—",
                       symbol: "tag.fill", caption: "Revenue ÷ units sold")
            profitTile
            MetricTile(title: "Revenue vs investment",
                       value: performance.revenueMultiple.map(\.multipleText) ?? "—",
                       symbol: "arrow.up.forward.circle.fill",
                       caption: performance.investment > 0 ? "Revenue ÷ \(performance.investment.money(currency))" : "No investment entered")
            MetricTile(title: "Sales recorded", value: performance.salesCount.formatted(), symbol: "cart.fill",
                       caption: performance.hasSales
                           ? "\((Double(performance.units) / Double(performance.salesCount)).formatted(.number.precision(.fractionLength(0...1)))) units per sale"
                           : "None yet")
            if let daysRunning, daysRunning > 0 {
                MetricTile(title: "Revenue per day", value: (performance.revenue / Double(daysRunning)).money(currency),
                           symbol: "calendar", caption: "Over \(daysRunning) \(daysRunning == 1 ? "day" : "days")")
                MetricTile(title: "Units per day", value: (Double(performance.units) / Double(daysRunning))
                    .formatted(.number.precision(.fractionLength(0...1))),
                           symbol: "shippingbox.fill", caption: "\(performance.units) in total")
            }
        }
    }

    @ViewBuilder
    private var profitTile: some View {
        if let net = performance.netProfit {
            MetricTile(title: net >= 0 ? "Profit" : "Loss", value: abs(net).money(currency),
                       symbol: net >= 0 ? "arrow.up.right" : "arrow.down.right",
                       caption: "After product costs and investment",
                       valueTone: net >= 0 ? Theme.gain : Theme.loss)
        } else if performance.hasSales {
            MetricTile(title: "Profit", value: "—", symbol: "plusminus",
                       caption: missingCostCaption, captionTone: ChartPalette.warning)
        } else {
            MetricTile(title: "Profit", value: "—", symbol: "plusminus", caption: "Shows once you record sales")
        }
    }

    private var missingCostCaption: String {
        let names = performance.productsWithoutCost
        guard let first = names.first else { return "Add product costs to see profit" }
        return names.count == 1 ? "Add the cost of \(first) to see profit" : "Add costs for \(names.count) products to see profit"
    }
}
