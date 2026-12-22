#if DEBUG
import Foundation

/// Deterministic random numbers so sample data (and screenshots) are the same every run.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// A realistic café with four months of history, for Debug builds and previews only.
struct SampleData {
    var profile: BusinessProfile
    var products: [Product]
    var sales: [Sale]
    var expenses: [Expense]
    var customers: [Customer]
    var campaigns: [Campaign]

    static func cafe(now: Date = .now, calendar: Calendar = .current) -> SampleData {
        var rng = SplitMix64(seed: 20_241_214)
        let template = TemplateLibrary.template(id: "cafe")!
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today)! }

        let profile = BusinessProfile(
            name: "Roast & Crumb Café", category: .cafe, tagline: template.tagline,
            phone: "98765 43210", address: "12, 4th Cross, Indiranagar",
            city: "Bengaluru", openingHours: template.openingHours, accentColor: template.accentColor,
            currency: "INR", templateId: template.id,
            createdAt: day(-120), updatedAt: day(-3)
        )
        let products = template.makeProducts(now: day(-120))

        // Campaigns. Some sales below are tagged with them ("Came from").
        var happyHours = template.ideas[0].makeCampaign(now: day(-20))
        happyHours.id = "demo-happy-hours"
        happyHours.startDate = day(-20)
        happyHours.endDate = day(10)
        happyHours.placement = "Counter poster + Instagram"
        happyHours.spend = 1_200

        var hoarding = TemplateLibrary.commonIdeas[2].makeCampaign(now: day(-50))
        hoarding.id = "demo-hoarding"
        hoarding.title = "MG Road hoarding"
        hoarding.headline = "Freshly Brewed"
        hoarding.subheadline = "Roast & Crumb · 2 min from the metro"
        hoarding.startDate = day(-50)
        hoarding.endDate = day(40)
        hoarding.placement = "MG Road junction, facing the metro exit"
        hoarding.spend = 9_000

        var festival = TemplateLibrary.commonIdeas[0].makeCampaign(now: day(-75))
        festival.id = "demo-festival"
        festival.title = "Diwali offer"
        festival.headline = "Happy Diwali"
        festival.offerText = "15% OFF"
        festival.details = "On sweets boxes and hampers"
        festival.startDate = day(-75)
        festival.endDate = day(-61)
        festival.placement = "Flyers in the neighbourhood"
        festival.spend = 2_500

        var weekend = TemplateLibrary.commonIdeas[1].makeCampaign(now: day(-1))
        weekend.id = "demo-weekend"
        weekend.startDate = day(3)
        weekend.endDate = day(5)
        weekend.details = "On all cold coffees"

        // Customers.
        let names = ["Aarav Sharma", "Priya Nair", "Rohan Mehta", "Ananya Iyer", "Vikram Reddy", "Sneha Kulkarni",
                     "Arjun Rao", "Kavya Menon", "Rahul Gupta", "Ishita Das", "Karthik Subramanian", "Meera Pillai",
                     "Aditya Joshi", "Divya Krishnan", "Nikhil Verma", "Pooja Hegde", "Siddharth Bose", "Neha Agarwal",
                     "Varun Malhotra", "Tanvi Shetty", "Manish Patel", "Riya Kapoor", "Harsh Vardhan", "Lakshmi Narayan",
                     "Deepak Choudhary", "Shreya Ghosh", "Akash Singh", "Nandini Rao", "Gaurav Saxena", "Swati Mishra",
                     "Kunal Bhatt", "Aisha Khan", "Pranav Desai", "Simran Kaur", "Yash Thakur", "Anjali Bhat",
                     "Farhan Ali", "Bhavana Murthy", "Abhishek Jain", "Zoya Siddiqui"]
        var customers = names.enumerated().map { index, name in
            Customer(id: "demo-customer-\(index)", name: name,
                     phone: "9\(String(format: "%09d", 123_456_000 + index * 7_919))",
                     // The last few joined in the past three weeks.
                     createdAt: index >= 34 ? day(-20 + (index - 34) * 3) : day(-118 + index * 2))
        }
        // Weights: a few regulars come in far more often than everyone else; many are occasional.
        let weights: [Double] = customers.indices.map { index in index < 8 ? 6 : (index < 16 ? 1.5 : 0.12) }
        let weightTotal = weights.reduce(0, +)
        // Some former regulars stop coming in, so "lapsed" insights have something to show.
        let lapsedAfter: [Int: Int] = [3: -40, 9: -45, 14: -38, 21: -52]

        // Sales over 120 days.
        let itemWeights: [Double] = [10, 18, 12, 16, 8, 7, 9, 6]
        let itemWeightTotal = itemWeights.reduce(0, +)
        let hourWeights: [Int: Double] = [8: 6, 9: 9, 10: 7, 11: 5, 12: 6, 13: 7, 14: 4, 15: 4,
                                          16: 6, 17: 9, 18: 10, 19: 8, 20: 5, 21: 3]
        let hours = hourWeights.keys.sorted()
        let hourTotal = hourWeights.values.reduce(0, +)
        let weekdayFactor: [Int: Double] = [1: 1.35, 2: 0.85, 3: 0.7, 4: 0.9, 5: 0.95, 6: 1.1, 7: 1.45]

        func pick<T>(_ values: [T], weights: [Double], total: Double, rng: inout SplitMix64) -> T {
            var roll = Double.random(in: 0..<total, using: &rng)
            for (value, weight) in zip(values, weights) {
                if roll < weight { return value }
                roll -= weight
            }
            return values[values.count - 1]
        }

        var sales: [Sale] = []
        for offset in stride(from: -119, through: 0, by: 1) {
            let date = day(offset)
            let weekday = calendar.component(.weekday, from: date)
            let growth = 1 + Double(offset + 119) / 119 * 0.35 // slow, steady growth
            let count = Int((22 * (weekdayFactor[weekday] ?? 1) * growth).rounded()) + Int.random(in: -3...3, using: &rng)
            for _ in 0..<max(4, count) {
                let hour = pick(hours, weights: hours.map { hourWeights[$0]! }, total: hourTotal, rng: &rng)
                let minute = Int.random(in: 0..<60, using: &rng)
                let saleDate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date)!
                if saleDate > now { continue }

                var lines: [SaleItem] = []
                for _ in 0..<Int.random(in: 1...3, using: &rng) {
                    let product = pick(products, weights: itemWeights, total: itemWeightTotal, rng: &rng)
                    if let index = lines.firstIndex(where: { $0.productId == product.id }) {
                        lines[index].quantity += 1
                    } else {
                        lines.append(SaleItem(productId: product.id, name: product.name, quantity: 1,
                                              unitPrice: product.price, unitCost: product.cost))
                    }
                }

                let paymentRoll = Double.random(in: 0..<1, using: &rng)
                let payment: PaymentMethod = paymentRoll < 0.58 ? .upi : paymentRoll < 0.82 ? .cash : paymentRoll < 0.97 ? .card : .other

                var customerId: String?
                if Double.random(in: 0..<1, using: &rng) < 0.42 {
                    let candidate = pick(Array(customers.indices), weights: weights, total: weightTotal, rng: &rng)
                    let joined = customers[candidate].createdAt <= saleDate
                    let stillComing = lapsedAfter[candidate].map { offset < $0 } ?? true
                    if joined && stillComing { customerId = customers[candidate].id }
                }

                var campaignId: String?
                for campaign in [happyHours, hoarding, festival] where campaign.status(at: saleDate) == .live {
                    if Double.random(in: 0..<1, using: &rng) < 0.06 { campaignId = campaign.id }
                }
                if campaignId == happyHours.id, !(16...17).contains(hour) { campaignId = nil }

                let discount = campaignId == festival.id ? (lines.reduce(0) { $0 + $1.lineTotal } * 0.15).rounded() : 0
                sales.append(Sale(id: "demo-sale-\(sales.count)", date: saleDate, items: lines, discount: discount,
                                  paymentMethod: payment, customerId: customerId, campaignId: campaignId))
            }
        }

        // Customer counters, exactly as the store would maintain them.
        for sale in sales {
            guard let id = sale.customerId, let index = customers.firstIndex(where: { $0.id == id }) else { continue }
            customers[index].visitCount += 1
            customers[index].totalSpend += sale.total
            customers[index].lastVisitAt = max(customers[index].lastVisitAt ?? .distantPast, sale.date)
        }
        customers[1].note = "Oat-milk cappuccino, no sugar"
        customers[0].birthday = calendar.date(byAdding: .day, value: 6, to: calendar.date(byAdding: .year, value: -29, to: today)!)

        // Expenses.
        var expenses: [Expense] = []
        func addExpense(_ offset: Int, _ amount: Double, _ category: ExpenseCategory, _ note: String) {
            guard offset <= 0 else { return }
            expenses.append(Expense(id: "demo-expense-\(expenses.count)", date: day(offset).addingTimeInterval(11 * 3600),
                                    amount: amount, category: category, note: note))
        }
        for month in 0..<4 {
            let start = -119 + month * 30
            addExpense(start, 35_000, .rent, "Shop rent")
            addExpense(start + 1, 42_000, .salaries, "Staff salaries")
            addExpense(start + 5, Double(Int.random(in: 5_200...6_800, using: &rng)), .utilities, "Electricity bill")
        }
        for week in stride(from: -118, through: 0, by: 7) {
            addExpense(week, Double(Int.random(in: 9...13, using: &rng) * 1_000), .stock, "Coffee beans, milk & bakery supplies")
        }
        addExpense(-74, 2_500, .marketing, "Diwali flyers printing")
        addExpense(-50, 9_000, .marketing, "Hoarding rent + flex print")
        addExpense(-20, 1_200, .marketing, "Happy hours posters")
        addExpense(-33, 4_500, .maintenance, "Espresso machine service")

        let campaigns = [weekend, happyHours, hoarding, festival]

        return SampleData(profile: profile, products: products, sales: sales, expenses: expenses,
                          customers: customers, campaigns: campaigns)
    }
}
#endif
