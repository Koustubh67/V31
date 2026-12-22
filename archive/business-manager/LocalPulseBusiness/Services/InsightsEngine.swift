import Foundation

enum InsightPeriod: Int, CaseIterable, Identifiable {
    case week = 7, month = 30, quarter = 90

    var id: Int { rawValue }
    var days: Int { rawValue }

    var title: String {
        switch self {
        case .week: "7 days"
        case .month: "30 days"
        case .quarter: "90 days"
        }
    }

    var comparisonTitle: String {
        switch self {
        case .week: "vs previous 7 days"
        case .month: "vs previous 30 days"
        case .quarter: "vs previous 90 days"
        }
    }

    /// Current period: the last `days` calendar days including today.
    func currentRange(now: Date, calendar: Calendar = .current) -> Range<Date> {
        let startOfToday = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: startOfToday) ?? startOfToday
        let end = calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? now
        return start..<end
    }

    func previousRange(now: Date, calendar: Calendar = .current) -> Range<Date> {
        let current = currentRange(now: now, calendar: calendar)
        let start = calendar.date(byAdding: .day, value: -days, to: current.lowerBound) ?? current.lowerBound
        return start..<current.lowerBound
    }
}

struct InsightsInput {
    var period: InsightPeriod
    var now: Date
    var calendar: Calendar = .current
    var currency: String
    var currentSales: [Sale]
    var previousSales: [Sale]
    var currentExpenses: [Expense]
    var previousExpenses: [Expense]
    var customers: [Customer]
    var campaigns: [Campaign]
}

struct InsightsReport {
    struct DayPoint: Identifiable { let date: Date; let revenue: Double; let sales: Int; var id: Date { date } }
    struct HourPoint: Identifiable { let hour: Int; let label: String; let revenue: Double; let sales: Int; var id: Int { hour } }
    struct WeekdayPoint: Identifiable { let weekday: Int; let label: String; let revenue: Double; var id: Int { weekday } }
    struct ProductPoint: Identifiable { let name: String; let quantity: Int; let revenue: Double; var id: String { name } }
    struct PaymentPoint: Identifiable { let method: PaymentMethod; let revenue: Double; let sales: Int; var id: String { method.rawValue } }
    struct CustomerPoint: Identifiable { let customer: Customer; let spend: Double; let visits: Int; var id: String { customer.id } }
    /// What a poster or hoarding brought in: sales the merchant tagged with it ("Came from").
    struct CampaignPoint: Identifiable {
        let campaign: Campaign
        let revenue: Double
        let sales: Int
        /// Revenue for each unit of money spent on the campaign, e.g. 3.2 means 3.2× its cost.
        var returnOnSpend: Double? { campaign.spend > 0 ? revenue / campaign.spend : nil }
        var id: String { campaign.id }
    }

    let period: InsightPeriod
    let currency: String
    let revenue: Double
    let previousRevenue: Double
    let salesCount: Int
    let previousSalesCount: Int
    let expenses: Double
    let previousExpenses: Double
    let costOfGoods: Double
    /// Share of revenue whose cost is known; profit is only as good as this.
    let costCoverage: Double
    let daily: [DayPoint]
    let hourly: [HourPoint]
    let weekdays: [WeekdayPoint]
    let topProducts: [ProductPoint]
    let payments: [PaymentPoint]
    let newCustomers: Int
    let activeCustomers: Int
    let returningCustomers: Int
    let identifiedSalesShare: Double
    let topCustomers: [CustomerPoint]
    let lapsedCustomers: [Customer]
    let campaignResults: [CampaignPoint]
    let tips: [InsightTip]

    var averageTicket: Double { salesCount > 0 ? revenue / Double(salesCount) : 0 }
    var grossProfit: Double { revenue - costOfGoods }
    var netProfit: Double { revenue - costOfGoods - expenses }
    var hasData: Bool { salesCount > 0 || expenses > 0 }

    static func change(_ current: Double, _ previous: Double) -> Double? {
        previous > 0 ? (current - previous) / previous : nil
    }

    var revenueChange: Double? { Self.change(revenue, previousRevenue) }
    var salesChange: Double? { Self.change(Double(salesCount), Double(previousSalesCount)) }
    var expensesChange: Double? { Self.change(expenses, previousExpenses) }
}

struct InsightTip: Identifiable, Hashable {
    enum Tone: Int { case attention = 0, positive = 1, idea = 2 }

    let id: String
    let tone: Tone
    let symbol: String
    let title: String
    let message: String
}

/// Turns raw sales, expenses, customers and campaigns into the numbers and plain-language
/// tips on the Insights tab. Pure and deterministic, so it is unit-tested directly.
enum InsightsEngine {
    static let lapsedAfterDays = 30

    static func report(_ input: InsightsInput) -> InsightsReport {
        let calendar = input.calendar
        let range = input.period.currentRange(now: input.now, calendar: calendar)
        let previousRange = input.period.previousRange(now: input.now, calendar: calendar)
        let sales = input.currentSales.filter { range.contains($0.date) }
        let previousSales = input.previousSales.filter { previousRange.contains($0.date) }
        let expenses = input.currentExpenses.filter { range.contains($0.date) }
        let previousExpenses = input.previousExpenses.filter { previousRange.contains($0.date) }

        let revenue = sales.reduce(0) { $0 + $1.total }
        let previousRevenue = previousSales.reduce(0) { $0 + $1.total }
        let expenseTotal = expenses.reduce(0) { $0 + $1.amount }
        let previousExpenseTotal = previousExpenses.reduce(0) { $0 + $1.amount }

        // Cost of goods and how much of revenue it covers.
        var costOfGoods = 0.0
        var revenueWithCost = 0.0
        for sale in sales {
            for item in sale.items {
                if let cost = item.lineCost {
                    costOfGoods += cost
                    revenueWithCost += item.lineTotal
                }
            }
        }
        let grossLines = sales.reduce(0) { $0 + $1.items.reduce(0) { $0 + $1.lineTotal } }
        let costCoverage = grossLines > 0 ? revenueWithCost / grossLines : 0

        // Daily series (every day in range, zero-filled).
        var byDay: [Date: (Double, Int)] = [:]
        for sale in sales {
            let day = calendar.startOfDay(for: sale.date)
            let current = byDay[day] ?? (0, 0)
            byDay[day] = (current.0 + sale.total, current.1 + 1)
        }
        var daily: [InsightsReport.DayPoint] = []
        var cursor = range.lowerBound
        while cursor < range.upperBound {
            let value = byDay[cursor] ?? (0, 0)
            daily.append(.init(date: cursor, revenue: value.0, sales: value.1))
            cursor = calendar.date(byAdding: .day, value: 1, to: cursor) ?? range.upperBound
        }

        // Hours and weekdays.
        var hourRevenue = [Double](repeating: 0, count: 24)
        var hourSales = [Int](repeating: 0, count: 24)
        var weekdayRevenue = [Int: Double]()
        for sale in sales {
            let hour = calendar.component(.hour, from: sale.date)
            hourRevenue[hour] += sale.total
            hourSales[hour] += 1
            weekdayRevenue[calendar.component(.weekday, from: sale.date), default: 0] += sale.total
        }
        let activeHours = (0..<24).filter { hourSales[$0] > 0 }
        let hourly: [InsightsReport.HourPoint] = activeHours.isEmpty ? [] :
            (activeHours.first!...activeHours.last!).map {
                .init(hour: $0, label: hourLabel($0, calendar: calendar), revenue: hourRevenue[$0], sales: hourSales[$0])
            }
        let weekdayOrder = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
        let weekdays = weekdayOrder.map {
            InsightsReport.WeekdayPoint(weekday: $0, label: calendar.shortWeekdaySymbols[$0 - 1],
                                        revenue: weekdayRevenue[$0] ?? 0)
        }

        // Products.
        var productStats: [String: (Int, Double)] = [:]
        for sale in sales {
            for item in sale.items {
                let current = productStats[item.name] ?? (0, 0)
                productStats[item.name] = (current.0 + item.quantity, current.1 + item.lineTotal)
            }
        }
        let productPoints: [InsightsReport.ProductPoint] = productStats.map { name, stats in
            InsightsReport.ProductPoint(name: name, quantity: stats.0, revenue: stats.1)
        }
        let topProducts = productPoints.sorted { (a: InsightsReport.ProductPoint, b: InsightsReport.ProductPoint) -> Bool in
            a.revenue == b.revenue ? a.name < b.name : a.revenue > b.revenue
        }
        .prefix(6)

        // Payment methods in fixed order (colour follows the method).
        let payments = PaymentMethod.allCases.compactMap { method -> InsightsReport.PaymentPoint? in
            let matching = sales.filter { $0.paymentMethod == method }
            return matching.isEmpty ? nil : .init(method: method, revenue: matching.reduce(0) { $0 + $1.total }, sales: matching.count)
        }

        // Customers.
        let customersById = Dictionary(input.customers.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var visitsInPeriod: [String: (Int, Double)] = [:]
        for sale in sales {
            guard let id = sale.customerId else { continue }
            let current = visitsInPeriod[id] ?? (0, 0)
            visitsInPeriod[id] = (current.0 + 1, current.1 + sale.total)
        }
        let newCustomers = input.customers.filter { range.contains($0.createdAt) }.count
        let returning = visitsInPeriod.filter { id, stats in
            (customersById[id]?.visitCount ?? 0) > stats.0
        }.count
        let identifiedShare = sales.isEmpty ? 0 : Double(sales.filter { $0.customerId != nil }.count) / Double(sales.count)
        let topCustomers = visitsInPeriod.compactMap { id, stats -> InsightsReport.CustomerPoint? in
            customersById[id].map { .init(customer: $0, spend: stats.1, visits: stats.0) }
        }
        .sorted { $0.spend > $1.spend }
        .prefix(5)
        let lapsedCutoff = calendar.date(byAdding: .day, value: -lapsedAfterDays, to: input.now) ?? input.now
        let lapsed = input.customers
            .filter { ($0.lastVisitAt.map { $0 < lapsedCutoff } ?? false) && $0.visitCount > 0 }
            .sorted { $0.totalSpend > $1.totalSpend }

        // Campaigns: the sales tagged with each one in this period.
        let campaignResults = input.campaigns.map { campaign -> InsightsReport.CampaignPoint in
            let attributed = sales.filter { $0.campaignId == campaign.id }
            return .init(campaign: campaign, revenue: attributed.reduce(0) { $0 + $1.total }, sales: attributed.count)
        }
        .filter { $0.sales > 0 || $0.campaign.status(at: input.now) == .live }
        .sorted { ($0.revenue, $0.sales) > ($1.revenue, $1.sales) }

        var report = InsightsReport(
            period: input.period, currency: input.currency,
            revenue: revenue, previousRevenue: previousRevenue,
            salesCount: sales.count, previousSalesCount: previousSales.count,
            expenses: expenseTotal, previousExpenses: previousExpenseTotal,
            costOfGoods: costOfGoods, costCoverage: costCoverage,
            daily: daily, hourly: hourly, weekdays: weekdays,
            topProducts: Array(topProducts), payments: payments,
            newCustomers: newCustomers, activeCustomers: visitsInPeriod.count, returningCustomers: returning,
            identifiedSalesShare: identifiedShare, topCustomers: Array(topCustomers),
            lapsedCustomers: lapsed, campaignResults: campaignResults, tips: []
        )
        report = report.with(tips: tips(for: report, input: input))
        return report
    }

    // MARK: - Tips

    static func tips(for report: InsightsReport, input: InsightsInput) -> [InsightTip] {
        let currency = input.currency
        var tips: [InsightTip] = []

        guard report.salesCount > 0 else {
            return [InsightTip(id: "start", tone: .idea, symbol: "plus.circle",
                               title: "Record a few sales to unlock insights",
                               message: "Every sale you add shows your best sellers, busiest hours and returning customers.")]
        }

        if let change = report.revenueChange {
            if change >= 0.05 {
                tips.append(InsightTip(id: "trend-up", tone: .positive, symbol: "arrow.up.right",
                                       title: "Revenue up \(change.percentText)",
                                       message: "\(report.revenue.money(currency)) \(report.period.comparisonTitle). Keep doing what's working."))
            } else if change <= -0.05 {
                tips.append(InsightTip(id: "trend-down", tone: .attention, symbol: "arrow.down.right",
                                       title: "Revenue down \(abs(change).percentText)",
                                       message: "A short flash offer or a message to regulars who haven't been in lately can win back footfall."))
            }
        }

        let weekdayTotal = report.weekdays.reduce(0) { $0 + $1.revenue }
        if report.period.days >= 7, report.salesCount >= 10, weekdayTotal > 0,
           let best = report.weekdays.max(by: { $0.revenue < $1.revenue }) {
            let share = best.revenue / weekdayTotal
            let fullName = input.calendar.weekdaySymbols[best.weekday - 1]
            tips.append(InsightTip(id: "best-day", tone: .positive, symbol: "calendar",
                                   title: "\(fullName) is your strongest day",
                                   message: "\(share.percentText) of revenue. Be fully staffed and stocked on \(fullName)s."))
            let open = report.weekdays.filter { $0.revenue > 0 }
            if open.count >= 4, let quiet = open.min(by: { $0.revenue < $1.revenue }), quiet.revenue < best.revenue * 0.5 {
                let quietName = input.calendar.weekdaySymbols[quiet.weekday - 1]
                tips.append(InsightTip(id: "quiet-day", tone: .idea, symbol: "lightbulb",
                                       title: "\(quietName)s are quiet",
                                       message: "A \(quietName)-only offer poster could bring in more customers on your slowest day."))
            }
        }

        if let window = busiestWindow(report.hourly), report.salesCount >= 10 {
            tips.append(InsightTip(id: "peak-hours", tone: .idea, symbol: "clock",
                                   title: "Busiest \(window.label)",
                                   message: "\(window.share.percentText) of sales happen then. Prep ahead and avoid breaks in this window."))
        }

        if let top = report.topProducts.first, report.revenue > 0 {
            let share = top.revenue / report.revenue
            if share >= 0.15 {
                tips.append(InsightTip(id: "best-seller", tone: .positive, symbol: "star",
                                       title: "\(top.name) is your best seller",
                                       message: "\(share.percentText) of revenue. Feature it on your next poster."))
            }
        }

        if report.lapsedCustomers.count >= 3 {
            tips.append(InsightTip(id: "lapsed", tone: .attention, symbol: "person.badge.clock",
                                   title: "\(report.lapsedCustomers.count) regulars haven't visited in \(lapsedAfterDays)+ days",
                                   message: "Send them a WhatsApp offer from Customers to bring them back."))
        }

        if report.revenue > 0, report.expenses / report.revenue >= 0.7 {
            tips.append(InsightTip(id: "expenses-high", tone: .attention, symbol: "exclamationmark.triangle",
                                   title: "Expenses are \((report.expenses / report.revenue).percentText) of revenue",
                                   message: "Check your biggest expense categories in Sales › Expenses."))
        } else if let change = report.expensesChange, change >= 0.2 {
            tips.append(InsightTip(id: "expenses-up", tone: .attention, symbol: "arrow.up.forward.circle",
                                   title: "Expenses up \(change.percentText)",
                                   message: "\(report.expenses.money(currency)) \(report.period.comparisonTitle)."))
        }

        if let best = report.campaignResults.first(where: { $0.sales > 0 }) {
            let name = best.campaign.title.isEmpty ? best.campaign.headline : best.campaign.title
            let payback = best.returnOnSpend.map { String(format: " That's %.1f× what it cost.", $0) } ?? ""
            tips.append(InsightTip(id: "campaign-best", tone: .positive, symbol: "megaphone.fill",
                                   title: "“\(name)” brought in \(best.revenue.money(currency))",
                                   message: "From \(best.sales) \(best.sales == 1 ? "sale" : "sales") tagged with it.\(payback)"))
        }
        let weekAgo = input.calendar.date(byAdding: .day, value: -7, to: input.now) ?? input.now
        if let silent = report.campaignResults.first(where: {
            $0.sales == 0 && $0.campaign.status(at: input.now) == .live && $0.campaign.startDate < weekAgo
        })?.campaign {
            let name = silent.title.isEmpty ? silent.headline : silent.title
            tips.append(InsightTip(id: "campaign-silent", tone: .attention, symbol: "eye.slash",
                                   title: "No sales tagged to “\(name)” yet",
                                   message: "When a customer mentions it, pick it under “Came from” as you record the sale."))
        }

        if report.salesCount >= 20, report.identifiedSalesShare < 0.3 {
            tips.append(InsightTip(id: "identify", tone: .idea, symbol: "person.crop.circle.badge.plus",
                                   title: "Only \(report.identifiedSalesShare.percentText) of sales have a customer",
                                   message: "Add the customer when you record a sale to see who keeps coming back."))
        }

        return tips.sorted { $0.tone.rawValue < $1.tone.rawValue }.prefix(6).map { $0 }
    }

    /// The best two-hour window by sales count.
    static func busiestWindow(_ hourly: [InsightsReport.HourPoint]) -> (label: String, share: Double)? {
        let total = hourly.reduce(0) { $0 + $1.sales }
        guard total > 0, !hourly.isEmpty else { return nil }
        var best: (index: Int, sales: Int) = (0, -1)
        for index in hourly.indices {
            let sales = hourly[index].sales + (index + 1 < hourly.count ? hourly[index + 1].sales : 0)
            if sales > best.sales { best = (index, sales) }
        }
        let start = hourly[best.index].hour
        let endLabel = hourLabel((start + 2) % 24, calendar: .current)
        return ("\(hourLabel(start, calendar: .current))–\(endLabel)", Double(best.sales) / Double(total))
    }

    static func hourLabel(_ hour: Int, calendar: Calendar) -> String {
        let date = calendar.date(from: DateComponents(year: 2000, month: 1, day: 1, hour: hour)) ?? .now
        return date.formatted(.dateTime.hour(.defaultDigits(amPM: .abbreviated)))
    }

    /// "yyyy-MM-dd" for a calendar day.
    static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

private extension InsightsReport {
    func with(tips: [InsightTip]) -> InsightsReport {
        InsightsReport(
            period: period, currency: currency, revenue: revenue, previousRevenue: previousRevenue,
            salesCount: salesCount, previousSalesCount: previousSalesCount, expenses: expenses,
            previousExpenses: previousExpenses, costOfGoods: costOfGoods, costCoverage: costCoverage,
            daily: daily, hourly: hourly, weekdays: weekdays, topProducts: topProducts, payments: payments,
            newCustomers: newCustomers, activeCustomers: activeCustomers, returningCustomers: returningCustomers,
            identifiedSalesShare: identifiedSalesShare, topCustomers: topCustomers, lapsedCustomers: lapsedCustomers,
            campaignResults: campaignResults, tips: tips
        )
    }
}
