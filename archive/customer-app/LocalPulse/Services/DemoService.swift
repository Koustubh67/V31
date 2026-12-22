#if DEBUG
import Foundation

/// In-memory backend used by Debug builds when no `GoogleService-Info.plist` is bundled,
/// and by SwiftUI previews. Never compiled into Release builds.
///
/// Orders move through placed → preparing → ready → completed over about two minutes,
/// so status refresh and loyalty stamps can be exercised in the Simulator.
actor DemoService: LocalPulseService {
    private var catalog = DemoCatalog.make()
    private var orders: [String: Date] = [:]
    private var bookings: [String: Date] = [:]
    private var takenSlotIds: Set<String> = []

    private func simulateLatency() async {
        try? await Task.sleep(for: .milliseconds(350))
    }

    func businesses() async throws -> [Business] {
        await simulateLatency()
        return catalog.businesses.filter(\.isActive).sorted { $0.name < $1.name }
    }

    func business(id: String) async throws -> Business? {
        await simulateLatency()
        return catalog.businesses.first { $0.id == id && $0.isActive }
    }

    func menu(for businessId: String) async throws -> [MenuItem] {
        await simulateLatency()
        return (catalog.menus[businessId] ?? []).sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
    }

    func offers(for businessId: String) async throws -> [FlashOffer] {
        await simulateLatency()
        return (catalog.offers[businessId] ?? []).filter { !$0.isExpired() }
    }

    func liveOffers() async throws -> [FlashOffer] {
        await simulateLatency()
        return catalog.offers.values.flatMap { $0 }.filter { !$0.isExpired() }.sorted { $0.expiresAt < $1.expiresAt }
    }

    func bookedTimes(businessId: String, dateKey: String) async throws -> Set<String> {
        await simulateLatency()
        let prefix = "\(businessId)_\(dateKey)_"
        var taken = Set(takenSlotIds.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) })
        // A few pre-booked slots so the grid looks lived-in.
        for hour in 9...19 {
            for minute in [0, 15, 30, 45] {
                let key = String(format: "%02d%02d", hour, minute)
                if (prefix + key).unicodeScalars.reduce(0, { $0 + Int($1.value) }) % 4 == 0 {
                    taken.insert(key)
                }
            }
        }
        return taken
    }

    func placeOrder(_ draft: OrderDraft) async throws {
        await simulateLatency()
        orders[draft.orderId] = .now
    }

    func orderStatus(id: String) async throws -> RemoteOrderStatus {
        await simulateLatency()
        guard let placedAt = orders[id] else { throw LocalPulseError.notFound }
        let elapsed = Date.now.timeIntervalSince(placedAt)
        switch elapsed {
        case ..<20: return RemoteOrderStatus(status: .placed, etaMinutes: nil)
        case ..<60: return RemoteOrderStatus(status: .preparing, etaMinutes: 6)
        case ..<120: return RemoteOrderStatus(status: .ready, etaMinutes: 0)
        default: return RemoteOrderStatus(status: .completed, etaMinutes: nil)
        }
    }

    func book(_ draft: BookingDraft) async throws {
        await simulateLatency()
        let taken = try await bookedTimes(businessId: draft.businessId, dateKey: draft.slot.dateKey)
        guard !taken.contains(draft.slot.timeKey) else { throw LocalPulseError.slotTaken }
        takenSlotIds.insert(draft.slotId)
        bookings[draft.bookingId] = draft.slot.start
    }

    func bookingStatus(id: String) async throws -> RemoteBookingStatus {
        await simulateLatency()
        guard let start = bookings[id] else { throw LocalPulseError.notFound }
        return RemoteBookingStatus(status: start < .now ? .completed : .confirmed)
    }

    func claim(_ offer: FlashOffer) async throws -> VoucherReceipt {
        await simulateLatency()
        guard var list = catalog.offers[offer.businessId],
              let index = list.firstIndex(where: { $0.id == offer.id }) else { throw LocalPulseError.notFound }
        guard !list[index].isExpired() else { throw LocalPulseError.offerExpired }
        guard !list[index].isSoldOut else { throw LocalPulseError.offerSoldOut }
        list[index].remainingCount -= 1
        catalog.offers[offer.businessId] = list
        return VoucherReceipt(claimId: UUID().uuidString, code: VoucherCode.make())
    }
}

/// Sample storefronts mirroring `firebase/seed/seed-data.json`.
/// Replace with real launch businesses before App Store submission (Guideline 2.1).
struct DemoCatalog {
    var businesses: [Business]
    var menus: [String: [MenuItem]]
    var offers: [String: [FlashOffer]]

    static func make(now: Date = .now) -> DemoCatalog {
        let cafe = Business(
            id: "roast-and-crumb", name: "Roast & Crumb Cafe", tagline: "Small-batch coffee & fresh bakes",
            category: .cafe, accentColor: "#D97706", logoUrl: nil, bannerUrl: nil,
            address: "12 MG Road, Bengaluru 560001", phone: "+91 80 4000 1234",
            openingHours: "Daily · 7:30 AM – 10:00 PM", currency: "INR", timeZone: "Asia/Kolkata",
            modules: BusinessModules(menu: true, bookings: false, loyalty: true, offers: true),
            loyalty: LoyaltyProgram(requiredStamps: 6, reward: "A free coffee of your choice"),
            booking: nil, isActive: true
        )
        let barber = Business(
            id: "fade-factory", name: "Fade Factory Barbers", tagline: "Sharp cuts, zero waiting",
            category: .salon, accentColor: "#2563EB", logoUrl: nil, bannerUrl: nil,
            address: "4 Linking Road, Bandra West, Mumbai 400050", phone: "+91 22 4000 5678",
            openingHours: "Tue – Sun · 10:00 AM – 8:00 PM", currency: "INR", timeZone: "Asia/Kolkata",
            modules: BusinessModules(menu: false, bookings: true, loyalty: true, offers: true),
            loyalty: LoyaltyProgram(requiredStamps: 5, reward: "A free beard trim"),
            booking: BookingConfig(
                openTime: "10:00", closeTime: "20:00", slotMinutes: 30, daysAhead: 7, closedWeekdays: [2],
                services: [
                    BookableService(id: "haircut", name: "Classic Haircut", durationMinutes: 30, price: 400),
                    BookableService(id: "beard", name: "Beard Trim & Shape", durationMinutes: 20, price: 250),
                    BookableService(id: "combo", name: "Haircut + Beard", durationMinutes: 30, price: 600),
                ]
            ),
            isActive: true
        )
        let clinic = Business(
            id: "sunrise-clinic", name: "Sunrise Family Clinic", tagline: "General physician & child care",
            category: .clinic, accentColor: "#059669", logoUrl: nil, bannerUrl: nil,
            address: "22 Park Street, Kolkata 700016", phone: "+91 33 4000 9012",
            openingHours: "Mon – Sat · 9:00 AM – 1:00 PM", currency: "INR", timeZone: "Asia/Kolkata",
            modules: BusinessModules(menu: false, bookings: true, loyalty: false, offers: false),
            loyalty: nil,
            booking: BookingConfig(
                openTime: "09:00", closeTime: "13:00", slotMinutes: 15, daysAhead: 10, closedWeekdays: [1],
                services: [
                    BookableService(id: "consult", name: "General Consultation", durationMinutes: 15, price: 500),
                    BookableService(id: "child", name: "Child Wellness Check", durationMinutes: 15, price: 600),
                    BookableService(id: "followup", name: "Follow-up Visit", durationMinutes: 15, price: 300),
                ]
            ),
            isActive: true
        )
        let bakery = Business(
            id: "golden-crust", name: "Golden Crust Bakery", tagline: "Sourdough, cakes & everything baked today",
            category: .bakery, accentColor: "#DB2777", logoUrl: nil, bannerUrl: nil,
            address: "7 Jubilee Hills Road No. 36, Hyderabad 500033", phone: "+91 40 4000 3456",
            openingHours: "Daily · 8:00 AM – 9:00 PM", currency: "INR", timeZone: "Asia/Kolkata",
            modules: BusinessModules(menu: true, bookings: false, loyalty: true, offers: true),
            loyalty: LoyaltyProgram(requiredStamps: 8, reward: "A free slice of cake"),
            booking: nil, isActive: true
        )

        let size = ModifierGroup(id: "size", name: "Size", isRequired: true, allowsMultiple: false, options: [
            ModifierOption(id: "regular", name: "Regular", priceDelta: 0),
            ModifierOption(id: "large", name: "Large", priceDelta: 40),
        ])
        let milk = ModifierGroup(id: "milk", name: "Milk", isRequired: false, allowsMultiple: false, options: [
            ModifierOption(id: "oat", name: "Oat milk", priceDelta: 50),
            ModifierOption(id: "almond", name: "Almond milk", priceDelta: 50),
        ])
        let extras = ModifierGroup(id: "extras", name: "Extras", isRequired: false, allowsMultiple: true, options: [
            ModifierOption(id: "shot", name: "Extra shot", priceDelta: 40),
            ModifierOption(id: "vanilla", name: "Vanilla syrup", priceDelta: 30),
        ])

        func item(_ id: String, _ name: String, _ details: String, _ price: Double, _ category: String,
                  _ order: Int, dietary: [DietaryTag] = [], inStock: Bool = true,
                  modifiers: [ModifierGroup] = []) -> MenuItem {
            MenuItem(id: id, name: name, details: details, price: price, category: category,
                     inStock: inStock, dietary: dietary.map(\.rawValue), imageUrl: nil,
                     sortOrder: order, modifierGroups: modifiers)
        }

        let cafeMenu = [
            item("latte", "Iced Hazelnut Latte", "Double espresso, hazelnut, chilled milk over ice.", 220, "Coffee", 1,
                 dietary: [.vegetarian], modifiers: [size, milk, extras]),
            item("cappuccino", "Cappuccino", "Velvety microfoam, house espresso blend.", 180, "Coffee", 2,
                 dietary: [.vegetarian], modifiers: [size, milk, extras]),
            item("coldbrew", "Cold Brew Tonic", "18-hour cold brew over tonic and orange peel.", 240, "Coffee", 3,
                 dietary: [.vegan, .glutenFree, .dairyFree]),
            item("chai", "Masala Chai", "Assam tea simmered with ginger, cardamom and clove.", 120, "Tea", 4,
                 dietary: [.vegetarian, .glutenFree], modifiers: [size]),
            item("croissant", "Butter Croissant", "Laminated for three days. Flaky, golden, honest.", 150, "Bakes", 5,
                 dietary: [.vegetarian]),
            item("almond-croissant", "Almond Croissant", "Twice-baked with frangipane and toasted almonds.", 190, "Bakes", 6,
                 dietary: [.vegetarian], inStock: false),
            item("banana-bread", "Banana Walnut Bread", "Brown-butter banana loaf, served warm.", 160, "Bakes", 7,
                 dietary: [.vegetarian]),
            item("avo-toast", "Avocado Sourdough Toast", "Smashed avocado, chilli flakes, lime, seeds.", 320, "Food", 8,
                 dietary: [.vegan, .dairyFree]),
            item("panini", "Chicken Pesto Panini", "Grilled chicken, basil pesto, mozzarella.", 360, "Food", 9),
        ]
        let bakeryMenu = [
            item("sourdough", "Country Sourdough Loaf", "48-hour ferment, crackly crust. 750 g.", 280, "Breads", 1,
                 dietary: [.vegan, .dairyFree]),
            item("multigrain", "Multigrain Sandwich Bread", "Seeded and soft. Sliced to order.", 120, "Breads", 2,
                 dietary: [.vegetarian]),
            item("truffle", "Chocolate Truffle Pastry", "Dark chocolate ganache layers.", 140, "Pastries", 3,
                 dietary: [.vegetarian]),
            item("red-velvet", "Red Velvet Cupcake", "Cream cheese frosting.", 90, "Pastries", 4,
                 dietary: [.vegetarian]),
            item("black-forest", "Eggless Black Forest Cake (500 g)", "Cherries, cream and chocolate shavings.", 650, "Cakes", 5,
                 dietary: [.vegetarian], modifiers: [
                    ModifierGroup(id: "message", name: "Cake message", isRequired: false, allowsMultiple: false, options: [
                        ModifierOption(id: "birthday", name: "Happy Birthday", priceDelta: 0),
                        ModifierOption(id: "anniversary", name: "Happy Anniversary", priceDelta: 0),
                    ]),
                 ]),
        ]

        let offers: [String: [FlashOffer]] = [
            cafe.id: [
                FlashOffer(id: "bogo-croissant", businessId: cafe.id, title: "Buy 1 Get 1 Croissant",
                           details: "Show this voucher at the counter with any croissant.",
                           expiresAt: now.addingTimeInterval(2 * 3600), remainingCount: 12, totalCount: 20),
            ],
            barber.id: [
                FlashOffer(id: "last-minute-slot", businessId: barber.id, title: "Last-minute slot · 30% off",
                           details: "Valid on any haircut booked for today.",
                           expiresAt: now.addingTimeInterval(75 * 60), remainingCount: 2, totalCount: 3),
            ],
            bakery.id: [
                FlashOffer(id: "evening-pastries", businessId: bakery.id, title: "50% off unsold pastries",
                           details: "Today's pastries at half price until closing.",
                           expiresAt: now.addingTimeInterval(110 * 60), remainingCount: 18, totalCount: 25),
            ],
        ]

        return DemoCatalog(
            businesses: [cafe, barber, clinic, bakery],
            menus: [cafe.id: cafeMenu, bakery.id: bakeryMenu],
            offers: offers
        )
    }
}
#endif
