import Foundation

/// How a campaign (or all campaigns together) performed, calculated only from the sales the
/// merchant actually recorded. Nothing is estimated.
///
/// - Revenue, units and average selling price come straight from the sales.
/// - Profit needs a cost for every unit sold (`Sale.unitCost`). Until then it's not shown and
///   ROI is calculated on revenue instead, which the UI says.
struct Performance: Equatable {
    var investment: Double
    var revenue: Double
    var units: Int
    var salesCount: Int
    /// Cost of the units whose cost is known.
    var knownCost: Double
    /// Units sold without a known cost.
    var unitsWithoutCost: Int
    /// Names of products sold without a known cost (for "add a cost to…" hints).
    var productsWithoutCost: [String]

    static let zero = Performance(investment: 0, revenue: 0, units: 0, salesCount: 0, knownCost: 0,
                                  unitsWithoutCost: 0, productsWithoutCost: [])

    init(investment: Double, revenue: Double, units: Int, salesCount: Int, knownCost: Double,
         unitsWithoutCost: Int, productsWithoutCost: [String]) {
        self.investment = investment
        self.revenue = revenue
        self.units = units
        self.salesCount = salesCount
        self.knownCost = knownCost
        self.unitsWithoutCost = unitsWithoutCost
        self.productsWithoutCost = productsWithoutCost
    }

    init(investment: Double, sales: [Sale]) {
        var revenue = 0.0, units = 0, knownCost = 0.0, unitsWithoutCost = 0
        var missing: [String] = []
        for sale in sales {
            revenue += sale.total
            units += sale.quantity
            if let cost = sale.cost {
                knownCost += cost
            } else {
                unitsWithoutCost += sale.quantity
                if !missing.contains(sale.productName) { missing.append(sale.productName) }
            }
        }
        self.init(investment: max(0, investment), revenue: revenue, units: units, salesCount: sales.count,
                  knownCost: knownCost, unitsWithoutCost: unitsWithoutCost, productsWithoutCost: missing)
    }

    /// All campaigns together.
    static func combined(_ parts: [Performance]) -> Performance {
        parts.reduce(.zero) { total, part in
            Performance(
                investment: total.investment + part.investment,
                revenue: total.revenue + part.revenue,
                units: total.units + part.units,
                salesCount: total.salesCount + part.salesCount,
                knownCost: total.knownCost + part.knownCost,
                unitsWithoutCost: total.unitsWithoutCost + part.unitsWithoutCost,
                productsWithoutCost: total.productsWithoutCost + part.productsWithoutCost.filter { !total.productsWithoutCost.contains($0) }
            )
        }
    }

    var hasSales: Bool { salesCount > 0 }

    /// Every unit sold has a cost, so profit can be shown.
    var hasCompleteCosts: Bool { hasSales && unitsWithoutCost == 0 }

    /// Revenue ÷ units sold.
    var averageSellingPrice: Double? { units > 0 ? revenue / Double(units) : nil }

    /// Revenue minus the cost of what was sold. Nil until every sale has a cost.
    var grossProfit: Double? { hasCompleteCosts ? revenue - knownCost : nil }

    /// Profit after product costs and the investment. Negative is a loss.
    var netProfit: Double? { grossProfit.map { $0 - investment } }

    /// Revenue minus the investment, before product costs.
    var revenueAfterInvestment: Double { revenue - investment }

    /// What the campaign has earned back so far: profit when costs are known, else revenue.
    var earned: Double { grossProfit ?? revenue }

    /// True when ROI and payback use profit rather than revenue.
    var isProfitBased: Bool { grossProfit != nil }

    /// (Earned − investment) ÷ investment. 1.5 means +150%.
    var roi: Double? { investment > 0 ? (earned - investment) / investment : nil }

    /// Revenue ÷ investment, e.g. 3.2 means sales were 3.2× what was invested.
    var revenueMultiple: Double? { investment > 0 ? revenue / investment : nil }

    /// Earned ÷ investment: 1 means the investment is paid back.
    var payback: Double? { investment > 0 ? earned / investment : nil }

    var isPaidBack: Bool { (payback ?? 0) >= 1 }
}

// MARK: - Breakdowns for charts and lists

enum PerformanceSeries {
    struct DayPoint: Identifiable, Equatable {
        let date: Date
        let revenue: Double
        let units: Int
        /// Running total of what was earned (profit when costs are known, else revenue).
        let cumulativeEarned: Double
        var id: Date { date }
    }

    struct ProductPoint: Identifiable, Equatable {
        let name: String
        let units: Int
        let revenue: Double
        /// Revenue ÷ units for this product.
        var averagePrice: Double { units > 0 ? revenue / Double(units) : 0 }
        var id: String { name }
    }

    /// One point per day from `start` to `end` (inclusive), with days without sales at zero.
    static func daily(_ sales: [Sale], from start: Date, to end: Date, profitBased: Bool,
                      calendar: Calendar = .current) -> [DayPoint] {
        let first = calendar.startOfDay(for: start)
        let last = calendar.startOfDay(for: max(start, end))
        var byDay: [Date: (revenue: Double, units: Int, earned: Double)] = [:]
        for sale in sales {
            let day = calendar.startOfDay(for: sale.date)
            var entry = byDay[day] ?? (0, 0, 0)
            entry.revenue += sale.total
            entry.units += sale.quantity
            entry.earned += profitBased ? sale.total - (sale.cost ?? 0) : sale.total
            byDay[day] = entry
        }
        // Sales recorded before the start still count towards the running total.
        var running = byDay.filter { $0.key < first }.reduce(0) { $0 + $1.value.earned }
        var points: [DayPoint] = []
        var day = first
        while day <= last, points.count < 1_000 {
            let entry = byDay[day] ?? (0, 0, 0)
            running += entry.earned
            points.append(DayPoint(date: day, revenue: entry.revenue, units: entry.units, cumulativeEarned: running))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return points
    }

    /// Products ranked by revenue, highest first.
    static func products(_ sales: [Sale]) -> [ProductPoint] {
        var totals: [String: (units: Int, revenue: Double)] = [:]
        for sale in sales {
            let key = sale.productName
            var entry = totals[key] ?? (0, 0)
            entry.units += sale.quantity
            entry.revenue += sale.total
            totals[key] = entry
        }
        return totals.map { ProductPoint(name: $0.key, units: $0.value.units, revenue: $0.value.revenue) }
            .sorted { ($0.revenue, $1.name) > ($1.revenue, $0.name) }
    }

    /// The first day the running total reached the investment, if it has.
    static func paybackDate(_ points: [DayPoint], investment: Double) -> Date? {
        guard investment > 0 else { return nil }
        return points.first { $0.cumulativeEarned >= investment }?.date
    }
}
