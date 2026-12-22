import XCTest
@testable import LocalPulseBusiness

final class LedgerTests: XCTestCase {
    func testSaleTotalAppliesDiscountAndNeverGoesNegative() {
        let items = [SaleItem(productId: "a", name: "Coffee", quantity: 2, unitPrice: 150, unitCost: 40),
                     SaleItem(productId: nil, name: "Custom", quantity: 1, unitPrice: 100, unitCost: nil)]
        let sale = Sale(date: .now, items: items, discount: 50, paymentMethod: .upi)
        XCTAssertEqual(sale.total, 350)
        XCTAssertEqual(sale.itemCount, 3)
        XCTAssertEqual(sale.knownCost, 80)
        XCTAssertEqual(sale.summary, "2× Coffee, Custom")

        let overDiscounted = Sale(date: .now, items: items, discount: 1_000, paymentMethod: .cash)
        XCTAssertEqual(overDiscounted.total, 0)
        XCTAssertEqual(Sale(date: .now, items: items, discount: -20, paymentMethod: .cash).total, 400)
    }

    func testUnknownEnumValuesDecodeToFallbacks() throws {
        let json = #"{"id":"1","date":0,"items":[],"discount":0,"total":0,"paymentMethod":"crypto"}"#
        let sale = try JSONDecoder().decode(Sale.self, from: Data(json.utf8))
        XCTAssertEqual(sale.paymentMethod, .other)
    }
}

final class CampaignEncodingTests: XCTestCase {
    func testEncodesOnlyCampaignFields() throws {
        let campaign = Campaign.blank(format: .banner, style: .boldOffer)
        let data = try JSONEncoder().encode(campaign)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for removed in ["scanCount", "scansByDay", "publicCode", "showQRCode"] {
            XCTAssertNil(object[removed], "\(removed) is no longer stored")
        }
        XCTAssertEqual(object["id"] as? String, campaign.id)
    }

    func testOldCampaignsWithQRFieldsStillDecode() throws {
        let campaign = Campaign.blank(format: .poster, style: .festive)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(campaign)) as? [String: Any])
        object["showQRCode"] = true
        object["publicCode"] = "abcdefghij"
        object["scanCount"] = 7
        let decoded = try JSONDecoder().decode(Campaign.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(decoded.id, campaign.id)
        XCTAssertEqual(decoded.headline, campaign.headline)
    }

    func testStatusFollowsDates() {
        var campaign = Campaign.blank(format: .square, style: .minimal)
        let now = Date.now
        campaign.startDate = now.addingTimeInterval(86_400)
        campaign.endDate = now.addingTimeInterval(2 * 86_400)
        XCTAssertEqual(campaign.status(at: now), .scheduled)
        XCTAssertEqual(campaign.status(at: now.addingTimeInterval(1.5 * 86_400)), .live)
        XCTAssertEqual(campaign.status(at: now.addingTimeInterval(3 * 86_400)), .ended)
    }
}

final class CSVExporterTests: XCTestCase {
    func testEscapesQuotesAndFormulaInjection() {
        XCTAssertEqual(CSVExporter.text("Plain"), "\"Plain\"")
        XCTAssertEqual(CSVExporter.text("Say \"hi\""), "\"Say \"\"hi\"\"\"")
        XCTAssertEqual(CSVExporter.text("=HYPERLINK(\"x\")"), "\"'=HYPERLINK(\"\"x\"\")\"")
        XCTAssertEqual(CSVExporter.text("+91 98765"), "\"'+91 98765\"")
        XCTAssertEqual(CSVExporter.text("@SUM(A1)"), "\"'@SUM(A1)\"")
        XCTAssertEqual(CSVExporter.number(12), "12")
        XCTAssertEqual(CSVExporter.number(12.5), "12.50")
    }

    func testSalesCSVHasHeaderAndOneRowPerSale() {
        let customer = Customer(name: "Asha, R", phone: "123")
        let sales = [
            Sale(date: .now, items: [SaleItem(productId: nil, name: "Tea", quantity: 2, unitPrice: 20, unitCost: nil)],
                 paymentMethod: .cash, customerId: customer.id),
            Sale(date: .now.addingTimeInterval(-60), items: [], paymentMethod: .upi, note: "line1\nline2"),
        ]
        let csv = CSVExporter.sales(sales, customers: [customer], campaigns: [], currency: "INR")
        XCTAssertTrue(csv.hasPrefix("\"Date\",\"Items\""))
        XCTAssertTrue(csv.contains("\"Asha, R\""))
        XCTAssertTrue(csv.contains("\"line1\nline2\""))
        XCTAssertEqual(csv.components(separatedBy: "\r\n").filter { !$0.isEmpty }.count, 3)
    }
}

final class InsightsEngineTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        calendar.locale = Locale(identifier: "en_IN")
        return calendar
    }()

    private func date(_ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour))!
    }

    private func sale(_ day: Int, _ hour: Int, _ name: String, _ price: Double, qty: Int = 1, method: PaymentMethod = .upi,
                      customer: String? = nil, campaign: String? = nil) -> Sale {
        Sale(date: date(day, hour), items: [SaleItem(productId: name, name: name, quantity: qty, unitPrice: price, unitCost: price * 0.3)],
             paymentMethod: method, customerId: customer, campaignId: campaign)
    }

    func testReportTotalsChangesAndTips() {
        let now = date(14, 20) // Saturday 14 March 2026, 8 PM
        // Current week: 8–14 March. Previous week: 1–7 March.
        var sales: [Sale] = []
        for day in 8...14 {
            sales.append(sale(day, 9, "Cappuccino", 200, customer: "regular"))
            sales.append(sale(day, 10, "Croissant", 100, method: .cash))
        }
        sales.append(sale(14, 18, "Cappuccino", 200, qty: 3, campaign: "c1"))
        let previous = (1...7).map { sale($0, 9, "Cappuccino", 200) }

        var regular = Customer(id: "regular", name: "Regular", createdAt: date(1, 9), visitCount: 20, totalSpend: 4_000, lastVisitAt: date(14, 9))
        regular.phone = "9876543210"
        let lapsed = (0..<3).map {
            Customer(id: "lapsed\($0)", name: "Lapsed \($0)", createdAt: date(1, 9), visitCount: 4, totalSpend: 800,
                     lastVisitAt: calendar.date(byAdding: .day, value: -45, to: now))
        }
        var campaign = Campaign.blank(format: .banner, style: .boldOffer, now: date(1, 9))
        campaign.id = "c1"
        campaign.title = "Hoarding"
        campaign.startDate = date(1, 0)
        campaign.endDate = date(30, 0)
        campaign.spend = 1_000
        var ended = Campaign.blank(format: .poster, style: .minimal, now: date(1, 9))
        ended.id = "old"
        ended.startDate = date(1, 0)
        ended.endDate = date(5, 0)

        let report = InsightsEngine.report(InsightsInput(
            period: .week, now: now, calendar: calendar, currency: "INR",
            currentSales: sales + previous, previousSales: sales + previous,
            currentExpenses: [Expense(id: "e", date: date(10, 11), amount: 500, category: .stock, note: "")],
            previousExpenses: [], customers: [regular] + lapsed, campaigns: [campaign, ended]
        ))

        XCTAssertEqual(report.salesCount, 15)
        XCTAssertEqual(report.revenue, 7 * 300 + 600)
        XCTAssertEqual(report.previousRevenue, 1_400)
        XCTAssertEqual(report.revenueChange ?? 0, (2_700 - 1_400) / 1_400, accuracy: 0.0001)
        XCTAssertEqual(report.daily.count, 7)
        XCTAssertEqual(report.topProducts.first?.name, "Cappuccino")
        XCTAssertEqual(report.payments.map(\.method), [.cash, .upi], "Payment order is fixed, not ranked")
        XCTAssertEqual(report.lapsedCustomers.count, 3)
        XCTAssertEqual(report.campaignResults.map(\.campaign.id), ["c1"], "Ended campaigns with no sales are left out")
        XCTAssertEqual(report.campaignResults.first?.sales, 1)
        XCTAssertEqual(report.campaignResults.first?.revenue, 600)
        XCTAssertEqual(report.campaignResults.first?.returnOnSpend ?? 0, 0.6, accuracy: 0.0001)
        XCTAssertEqual(report.costCoverage, 1, accuracy: 0.0001)
        XCTAssertEqual(report.netProfit, 2_700 * 0.7 - 500, accuracy: 0.01)

        let tipIds = Set(report.tips.map(\.id))
        XCTAssertTrue(tipIds.contains("trend-up"))
        XCTAssertTrue(tipIds.contains("best-seller"))
        XCTAssertTrue(tipIds.contains("lapsed"))
        XCTAssertTrue(tipIds.contains("campaign-best"))
        XCTAssertLessThanOrEqual(report.tips.count, 6)
        XCTAssertEqual(report.tips.first?.tone, .attention, "Things that need attention come first")
    }

    func testEmptyReportSuggestsRecordingSales() {
        let report = InsightsEngine.report(InsightsInput(
            period: .month, now: .now, currency: "INR", currentSales: [], previousSales: [],
            currentExpenses: [], previousExpenses: [], customers: [], campaigns: []))
        XCTAssertFalse(report.hasData)
        XCTAssertEqual(report.tips.map(\.id), ["start"])
        XCTAssertEqual(report.daily.count, 30)
    }

    func testLiveCampaignWithoutSalesGetsANudge() {
        let now = date(14, 20)
        var campaign = Campaign.blank(format: .poster, style: .boldOffer, now: date(1, 9))
        campaign.title = "Diwali poster"
        campaign.startDate = date(1, 0)
        campaign.endDate = date(30, 0)
        let report = InsightsEngine.report(InsightsInput(
            period: .week, now: now, calendar: calendar, currency: "INR",
            currentSales: [sale(14, 9, "Tea", 20)], previousSales: [],
            currentExpenses: [], previousExpenses: [], customers: [], campaigns: [campaign]))
        XCTAssertEqual(report.campaignResults.first?.sales, 0)
        XCTAssertNil(report.campaignResults.first?.returnOnSpend, "No spend entered, so no payback figure")
        XCTAssertTrue(report.tips.contains { $0.id == "campaign-silent" })
        XCTAssertFalse(report.tips.contains { $0.id == "campaign-best" })
    }

    func testBusiestWindow() {
        let hourly = [8, 9, 10, 11].map { InsightsReport.HourPoint(hour: $0, label: "\($0)", revenue: 0, sales: $0 == 9 || $0 == 10 ? 10 : 1) }
        let window = InsightsEngine.busiestWindow(hourly)
        XCTAssertEqual(window?.share ?? 0, 20.0 / 22.0, accuracy: 0.0001)
    }
}

#if DEBUG
final class SampleDataTests: XCTestCase {
    func testSampleCustomerCountersMatchSales() {
        let sample = SampleData.cafe()
        XCTAssertGreaterThan(sample.sales.count, 1_000)
        for customer in sample.customers {
            let sales = sample.sales.filter { $0.customerId == customer.id }
            XCTAssertEqual(customer.visitCount, sales.count)
            XCTAssertEqual(customer.totalSpend, sales.reduce(0) { $0 + $1.total }, accuracy: 0.01)
        }
        XCTAssertTrue(sample.sales.allSatisfy { $0.date <= .now })
    }

    func testDemoStoreSavesCampaignsAndCustomerCounters() async throws {
        let sample = SampleData.cafe()
        let store = DemoMerchantStore(sample: sample)
        var campaign = try XCTUnwrap(sample.campaigns.first)
        campaign.headline = "Edited"
        try await store.saveCampaign(campaign)
        let saved = try await store.campaigns().first { $0.id == campaign.id }
        XCTAssertEqual(saved?.headline, "Edited")

        let customer = sample.customers[0]
        let sale = Sale(date: .now, items: [SaleItem(productId: nil, name: "X", quantity: 1, unitPrice: 99, unitCost: nil)],
                        paymentMethod: .cash, customerId: customer.id)
        try await store.recordSale(sale, customerLastVisit: sale.date)
        let updated = try await store.customers().first { $0.id == customer.id }
        XCTAssertEqual(updated?.visitCount, customer.visitCount + 1)
        XCTAssertEqual(updated?.totalSpend ?? 0, customer.totalSpend + 99, accuracy: 0.01)
    }
}
#endif
