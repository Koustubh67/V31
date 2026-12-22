import XCTest
@testable import LocalPulseBusiness

final class SaleTests: XCTestCase {
    func testTotalIsPriceTimesQuantity() {
        let sale = Sale(campaignId: "c", productId: "p", productName: "Cold coffee", unitPrice: 220, quantity: 3, unitCost: 60, date: .now)
        XCTAssertEqual(sale.total, 660)
        XCTAssertEqual(sale.cost, 180)
    }

    func testBadInputIsClamped() {
        let sale = Sale(campaignId: "c", productId: nil, productName: "X", unitPrice: -5, quantity: 0, unitCost: -1, date: .now)
        XCTAssertEqual(sale.unitPrice, 0)
        XCTAssertEqual(sale.quantity, 1)
        XCTAssertEqual(sale.unitCost, 0)
        XCTAssertEqual(sale.total, 0)
    }

    func testCostIsUnknownWithoutAUnitCost() {
        let sale = Sale(campaignId: "c", productId: nil, productName: "X", unitPrice: 10, quantity: 2, date: .now)
        XCTAssertNil(sale.cost)
    }
}

final class PerformanceTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return calendar
    }()

    private func day(_ number: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 10, day: number, hour: hour))!
    }

    private func sale(_ name: String, _ price: Double, _ quantity: Int, cost: Double?, day number: Int = 1) -> Sale {
        Sale(campaignId: "c", productId: name, productName: name, unitPrice: price, quantity: quantity, unitCost: cost, date: day(number))
    }

    func testRevenueUnitsAndAverageSellingPrice() {
        let result = Performance(investment: 1_000, sales: [sale("Tea", 100, 10, cost: 40), sale("Cake", 200, 5, cost: 50)])
        XCTAssertEqual(result.revenue, 2_000)
        XCTAssertEqual(result.units, 15)
        XCTAssertEqual(result.salesCount, 2)
        XCTAssertEqual(result.averageSellingPrice ?? 0, 2_000.0 / 15, accuracy: 0.0001)
        XCTAssertEqual(result.revenueMultiple ?? 0, 2, accuracy: 0.0001, "Revenue against investment")
    }

    func testROIUsesProfitWhenEveryCostIsKnown() {
        let result = Performance(investment: 1_000, sales: [sale("Tea", 100, 10, cost: 40), sale("Cake", 200, 5, cost: 50)])
        XCTAssertTrue(result.hasCompleteCosts)
        XCTAssertTrue(result.isProfitBased)
        XCTAssertEqual(result.grossProfit, 2_000 - 650)
        XCTAssertEqual(result.netProfit, 350, "Revenue − product costs − investment")
        XCTAssertEqual(result.roi ?? 0, 0.35, accuracy: 0.0001)
        XCTAssertEqual(result.payback ?? 0, 1.35, accuracy: 0.0001)
        XCTAssertTrue(result.isPaidBack)
    }

    func testROIFallsBackToRevenueWhenACostIsMissing() {
        let result = Performance(investment: 1_000, sales: [sale("Tea", 100, 10, cost: 40), sale("Cake", 200, 5, cost: nil),
                                                           sale("Cake", 200, 1, cost: nil)])
        XCTAssertFalse(result.hasCompleteCosts)
        XCTAssertNil(result.grossProfit)
        XCTAssertNil(result.netProfit, "Profit is never shown from partial costs")
        XCTAssertEqual(result.revenueAfterInvestment, 1_200)
        XCTAssertEqual(result.roi ?? 0, 1.2, accuracy: 0.0001, "(Revenue − investment) ÷ investment")
        XCTAssertEqual(result.unitsWithoutCost, 6)
        XCTAssertEqual(result.productsWithoutCost, ["Cake"])
    }

    func testLossMakingCampaign() {
        let result = Performance(investment: 5_000, sales: [sale("Tea", 100, 10, cost: 30)])
        XCTAssertEqual(result.netProfit, 700 - 5_000)
        XCTAssertEqual(result.roi ?? 0, (700 - 5_000) / 5_000.0, accuracy: 0.0001)
        XCTAssertFalse(result.isPaidBack)
        XCTAssertEqual(result.payback ?? 0, 0.14, accuracy: 0.0001)
    }

    func testNoSalesAndNoInvestment() {
        let empty = Performance(investment: 500, sales: [])
        XCTAssertFalse(empty.hasSales)
        XCTAssertNil(empty.averageSellingPrice)
        XCTAssertNil(empty.netProfit)
        XCTAssertEqual(empty.payback, 0)

        let free = Performance(investment: 0, sales: [sale("Tea", 100, 2, cost: nil)])
        XCTAssertNil(free.roi, "No ROI without an investment")
        XCTAssertNil(free.revenueMultiple)
        XCTAssertNil(free.payback)
        XCTAssertEqual(free.revenue, 200)
    }

    func testCombinedAddsUpCampaigns() {
        let a = Performance(investment: 1_000, sales: [sale("Tea", 100, 10, cost: 40)])
        let b = Performance(investment: 500, sales: [sale("Cake", 200, 2, cost: nil)])
        let all = Performance.combined([a, b])
        XCTAssertEqual(all.investment, 1_500)
        XCTAssertEqual(all.revenue, 1_400)
        XCTAssertEqual(all.units, 12)
        XCTAssertEqual(all.salesCount, 2)
        XCTAssertNil(all.netProfit, "One campaign is missing costs")
        XCTAssertEqual(all.productsWithoutCost, ["Cake"])
        XCTAssertEqual(Performance.combined([]), .zero)
    }

    func testDailySeriesFillsGapsAndRunsATotal() {
        let sales = [sale("Tea", 100, 2, cost: 40, day: 3), sale("Tea", 100, 1, cost: 40, day: 3), sale("Tea", 100, 5, cost: 40, day: 5)]
        let points = PerformanceSeries.daily(sales, from: day(2), to: day(6), profitBased: false, calendar: calendar)
        XCTAssertEqual(points.count, 5)
        XCTAssertEqual(points.map(\.revenue), [0, 300, 0, 500, 0])
        XCTAssertEqual(points.map(\.units), [0, 3, 0, 5, 0])
        XCTAssertEqual(points.map(\.cumulativeEarned), [0, 300, 300, 800, 800])

        let profit = PerformanceSeries.daily(sales, from: day(2), to: day(6), profitBased: true, calendar: calendar)
        XCTAssertEqual(profit.last?.cumulativeEarned, 800 - 8 * 40)

        XCTAssertEqual(PerformanceSeries.paybackDate(points, investment: 500), calendar.startOfDay(for: day(5)))
        XCTAssertNil(PerformanceSeries.paybackDate(points, investment: 1_000))
    }

    func testSalesBeforeTheStartStillCount() {
        let points = PerformanceSeries.daily([sale("Tea", 100, 1, cost: nil, day: 1)], from: day(3), to: day(4),
                                             profitBased: false, calendar: calendar)
        XCTAssertEqual(points.first?.cumulativeEarned, 100)
    }

    func testProductBreakdownRanksByRevenue() {
        let products = PerformanceSeries.products([sale("Tea", 20, 10, cost: nil), sale("Cake", 140, 2, cost: nil),
                                                   sale("Tea", 25, 4, cost: nil), sale("Bun", 30, 1, cost: nil)])
        XCTAssertEqual(products.map(\.name), ["Tea", "Cake", "Bun"])
        XCTAssertEqual(products.first?.units, 14)
        XCTAssertEqual(products.first?.revenue, 300)
        XCTAssertEqual(products.first?.averagePrice ?? 0, 300.0 / 14, accuracy: 0.0001)
    }
}

final class CampaignTests: XCTestCase {
    func testStatusFollowsWholeDays() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let noon = today.addingTimeInterval(12 * 3600)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today)! }

        XCTAssertEqual(Campaign(name: "A", investment: 1, startDate: day(1)).status(at: noon), .scheduled)
        XCTAssertEqual(Campaign(name: "B", investment: 1, startDate: day(0)).status(at: noon), .live, "No end date: runs on")
        XCTAssertEqual(Campaign(name: "C", investment: 1, startDate: day(-5), endDate: day(0)).status(at: noon), .live,
                       "Still live on its last day")
        XCTAssertEqual(Campaign(name: "D", investment: 1, startDate: day(-5), endDate: day(-1)).status(at: noon), .ended)
    }

    func testDaysRunning() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today)! }
        XCTAssertEqual(Campaign(name: "A", investment: 1, startDate: day(-4)).daysRunning(), 5)
        XCTAssertEqual(Campaign(name: "B", investment: 1, startDate: day(-10), endDate: day(-8)).daysRunning(), 3)
        XCTAssertEqual(Campaign(name: "C", investment: 1, startDate: day(2)).daysRunning(), 0)
    }
}

final class CSVExporterTests: XCTestCase {
    func testEscapesQuotesAndFormulaInjection() {
        XCTAssertEqual(CSVExporter.text("Plain"), "\"Plain\"")
        XCTAssertEqual(CSVExporter.text("Say \"hi\""), "\"Say \"\"hi\"\"\"")
        XCTAssertEqual(CSVExporter.text("=HYPERLINK(\"x\")"), "\"'=HYPERLINK(\"\"x\"\")\"")
        XCTAssertEqual(CSVExporter.text("+91 98765"), "\"'+91 98765\"")
        XCTAssertEqual(CSVExporter.number(12), "12")
        XCTAssertEqual(CSVExporter.number(12.5), "12.50")
    }

    func testSalesAndCampaignSheets() {
        let campaign = Campaign(name: "Diwali, hoarding", channel: .hoarding, investment: 1_000, startDate: .now)
        let sales = [
            Sale(campaignId: campaign.id, productId: nil, productName: "Tea", unitPrice: 20, quantity: 3, unitCost: 5, date: .now),
            Sale(campaignId: campaign.id, productId: nil, productName: "Cake", unitPrice: 100, quantity: 1, date: .now.addingTimeInterval(-60)),
        ]
        let csv = CSVExporter.sales(sales, campaigns: [campaign], currency: "INR")
        XCTAssertTrue(csv.hasPrefix("\"Date\",\"Campaign\""))
        XCTAssertTrue(csv.contains("\"Diwali, hoarding\",\"Tea\",3,20,60,5"))
        XCTAssertEqual(csv.components(separatedBy: "\r\n").filter { !$0.isEmpty }.count, 3)

        let summary = CSVExporter.campaigns([campaign], performance: { Performance(investment: $0.investment, sales: sales) }, currency: "INR")
        XCTAssertTrue(summary.contains("\"Diwali, hoarding\",\"Hoarding\""))
        XCTAssertTrue(summary.contains(",1000,160,4,40,,-84.0"), summary)
    }
}

#if DEBUG
final class SampleDataTests: XCTestCase {
    func testSampleIsConsistent() {
        let sample = SampleData.cafe()
        let campaignIds = Set(sample.campaigns.map(\.id))
        XCTAssertGreaterThan(sample.sales.count, 100)
        XCTAssertTrue(sample.sales.allSatisfy { campaignIds.contains($0.campaignId) })
        XCTAssertTrue(sample.sales.allSatisfy { $0.date <= .now })
        XCTAssertTrue(sample.sales.allSatisfy { abs($0.total - $0.unitPrice * Double($0.quantity)) < 0.001 })
        let results = sample.campaigns.map { campaign in
            Performance(investment: campaign.investment, sales: sample.sales.filter { $0.campaignId == campaign.id })
        }
        XCTAssertTrue(results.contains { $0.isPaidBack }, "Shows a campaign that paid off")
        XCTAssertTrue(results.contains { $0.hasSales && !$0.isPaidBack }, "…and one that hasn't")
        XCTAssertTrue(results.contains { !$0.hasSales }, "…and one with no sales yet")
    }

    @MainActor
    func testRecordingASaleUpdatesPerformanceEverywhere() async throws {
        let product = Product(name: "Cold coffee", price: 220, cost: 60)
        let other = Product(name: "Brownie", price: 120)
        let campaign = Campaign(name: "Reels", channel: .socialMedia, investment: 1_000, startDate: .now, productIds: [product.id])
        let sample = SampleData(profile: BusinessProfile(name: "Test", currency: "INR"), products: [product, other],
                                campaigns: [campaign], sales: [])
        let session = MerchantSession(store: DemoMerchantStore(sample: sample), profile: sample.profile, isDemo: true)
        await session.loadAll()
        XCTAssertFalse(session.performance(for: campaign).hasSales)

        // Record
        var sale = Sale(campaignId: campaign.id, productId: product.id, productName: product.name,
                        unitPrice: 220, quantity: 5, unitCost: product.cost, date: .now)
        try await session.saveSale(sale)
        XCTAssertEqual(session.performance(for: campaign).revenue, 1_100)
        XCTAssertEqual(session.performance(for: campaign).netProfit, 1_100 - 300 - 1_000)
        XCTAssertEqual(session.overall.revenue, 1_100)

        // Edit
        sale = Sale(id: sale.id, campaignId: campaign.id, productId: product.id, productName: product.name,
                    unitPrice: 200, quantity: 10, unitCost: product.cost, date: sale.date, createdAt: sale.createdAt)
        try await session.saveSale(sale)
        XCTAssertEqual(session.sales.count, 1, "Editing replaces the sale")
        XCTAssertEqual(session.performance(for: campaign).units, 10)
        XCTAssertEqual(session.performance(for: campaign).averageSellingPrice, 200)

        // A product sold for the campaign joins it.
        let brownie = Sale(campaignId: campaign.id, productId: other.id, productName: other.name, unitPrice: 120, quantity: 1, date: .now)
        try await session.saveSale(brownie)
        XCTAssertEqual(session.campaign(id: campaign.id)?.productIds, [product.id, other.id])
        XCTAssertNil(session.performance(for: campaign).netProfit, "Brownie has no cost, so no profit yet")

        // Delete one, then the campaign with the rest.
        try await session.deleteSale(brownie)
        XCTAssertEqual(session.performance(for: campaign).salesCount, 1)
        try await session.deleteCampaign(campaign)
        XCTAssertTrue(session.sales.isEmpty)
        XCTAssertEqual(session.overall, .zero)
        let stored = try await session.store.sales()
        XCTAssertTrue(stored.isEmpty, "The campaign's sales are deleted with it")
    }
}
#endif
