#if DEBUG
import Foundation

/// In-memory store for Debug builds without a Firebase config, and for previews.
/// Never compiled into Release builds.
actor DemoMerchantStore: MerchantStore {
    private var profile: BusinessProfile?
    private var productList: [Product] = []
    private var campaignList: [Campaign] = []
    private var saleList: [Sale] = []

    init() {}

    init(sample: SampleData) {
        profile = sample.profile
        productList = sample.products
        campaignList = sample.campaigns
        saleList = sample.sales
    }

    private func pause() async { try? await Task.sleep(for: .milliseconds(120)) }

    func loadProfile() async throws -> BusinessProfile? { await pause(); return profile }

    func createBusiness(profile: BusinessProfile) async throws {
        await pause()
        self.profile = profile
    }

    func saveProfile(_ profile: BusinessProfile) async throws { self.profile = profile }

    func products() async throws -> [Product] {
        await pause()
        return productList.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func saveProduct(_ product: Product) async throws { upsert(&productList, product) }
    func deleteProduct(id: String) async throws { productList.removeAll { $0.id == id } }

    func campaigns() async throws -> [Campaign] {
        await pause()
        return campaignList.sorted { $0.startDate > $1.startDate }
    }

    func saveCampaign(_ campaign: Campaign) async throws { upsert(&campaignList, campaign) }

    func deleteCampaign(id: String) async throws {
        campaignList.removeAll { $0.id == id }
        saleList.removeAll { $0.campaignId == id }
    }

    func sales() async throws -> [Sale] {
        await pause()
        return saleList.sorted { $0.date > $1.date }
    }

    func saveSale(_ sale: Sale) async throws { upsert(&saleList, sale) }
    func deleteSale(id: String) async throws { saleList.removeAll { $0.id == id } }

    func saveSession(_ session: SessionInfo) async throws {}

    func deleteEverything() async throws {
        profile = nil
        productList = []
        campaignList = []
        saleList = []
    }

    private func upsert<T: Identifiable>(_ list: inout [T], _ value: T) where T.ID == String {
        if let index = list.firstIndex(where: { $0.id == value.id }) {
            list[index] = value
        } else {
            list.append(value)
        }
    }
}

/// A café with five campaigns and a few weeks of real-looking sales. Debug builds only.
struct SampleData {
    var profile: BusinessProfile
    var products: [Product]
    var campaigns: [Campaign]
    var sales: [Sale]

    static func cafe(now: Date = .now, calendar: Calendar = .current) -> SampleData {
        var random = SeededRandom(seed: 7)
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today) ?? today }

        let combo = Product(name: "Weekend brunch combo", price: 499, cost: 190, createdAt: day(-90))
        let brownie = Product(name: "Walnut brownie", price: 120, cost: 38, createdAt: day(-90))
        let coldCoffee = Product(name: "Cold coffee", price: 220, cost: 62, createdAt: day(-90))
        let croissant = Product(name: "Butter croissant", price: 150, cost: 55, createdAt: day(-90))
        let cappuccino = Product(name: "Cappuccino", price: 180, cost: 45, createdAt: day(-90))
        let party = Product(name: "Birthday party package", price: 4_500, cost: 2_100, kind: .service, createdAt: day(-90))
        let products = [combo, brownie, coldCoffee, croissant, cappuccino, party]

        let hoarding = Campaign(name: "Diwali hoarding, MG Road", channel: .hoarding, investment: 18_000,
                                startDate: day(-44), endDate: day(-15), productIds: [combo.id, brownie.id, party.id],
                                createdAt: day(-46))
        let reels = Campaign(name: "Instagram reels boost", channel: .socialMedia, investment: 4_500,
                             startDate: day(-20), productIds: [coldCoffee.id, croissant.id], createdAt: day(-21))
        let flyers = Campaign(name: "College flyers", channel: .flyers, investment: 2_500,
                              startDate: day(-11), endDate: day(3), productIds: [cappuccino.id, brownie.id],
                              createdAt: day(-12))
        let newspaper = Campaign(name: "Times newspaper insert", channel: .newspaper, investment: 9_000,
                                 startDate: day(-70), endDate: day(-56), productIds: [combo.id, cappuccino.id],
                                 createdAt: day(-72))
        let christmas = Campaign(name: "Christmas window poster", channel: .poster, investment: 1_200,
                                 startDate: day(6), endDate: day(20), productIds: [brownie.id], createdAt: day(-1))
        let campaigns = [christmas, flyers, reels, hoarding, newspaper]

        var sales: [Sale] = []
        func add(_ campaign: Campaign, _ product: Product, days: ClosedRange<Int>, perDay: ClosedRange<Int>,
                 quantity: ClosedRange<Int>, discountChance: Double = 0.15) {
            for offset in days where offset <= 0 {
                let count = random.next(in: perDay)
                for _ in 0..<count {
                    let price = random.chance(discountChance) ? (product.price * 0.9).rounded() : product.price
                    let time = calendar.date(byAdding: .minute, value: random.next(in: 540...1_260), to: day(offset)) ?? day(offset)
                    guard time <= now else { continue }
                    sales.append(Sale(campaignId: campaign.id, productId: product.id, productName: product.name,
                                      unitPrice: price, quantity: random.next(in: quantity), unitCost: product.cost,
                                      date: time, createdAt: time))
                }
            }
        }
        add(hoarding, combo, days: -44...(-12), perDay: 0...3, quantity: 1...3)
        add(hoarding, brownie, days: -44...(-12), perDay: 1...4, quantity: 1...4)
        add(hoarding, party, days: -40...(-14), perDay: 0...1, quantity: 1...1, discountChance: 0)
        add(reels, coldCoffee, days: -20...0, perDay: 1...5, quantity: 1...3)
        add(reels, croissant, days: -18...0, perDay: 0...3, quantity: 1...2)
        add(flyers, cappuccino, days: -11...0, perDay: 0...4, quantity: 1...2, discountChance: 0.4)
        add(flyers, brownie, days: -10...0, perDay: 0...2, quantity: 1...2)
        add(newspaper, combo, days: -70...(-50), perDay: 0...1, quantity: 1...2)
        add(newspaper, cappuccino, days: -68...(-52), perDay: 0...1, quantity: 1...2)

        return SampleData(profile: BusinessProfile(name: "Roast & Crumb Café", currency: "INR", createdAt: day(-90), updatedAt: day(-90)),
                          products: products, campaigns: campaigns, sales: sales.sorted { $0.date > $1.date })
    }
}

/// Deterministic random numbers, so the sample looks the same on every launch.
struct SeededRandom {
    private var state: UInt64

    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }

    mutating func nextUInt64() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }

    mutating func next(in range: ClosedRange<Int>) -> Int {
        let width = UInt64(range.upperBound - range.lowerBound + 1)
        return range.lowerBound + Int(nextUInt64() % width)
    }

    mutating func chance(_ probability: Double) -> Bool {
        Double(nextUInt64() % 10_000) / 10_000 < probability
    }
}
#endif
