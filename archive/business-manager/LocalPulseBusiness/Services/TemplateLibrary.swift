import Foundation

/// A ready-made starting point for a type of business: catalogue, hours, colour and campaign ideas.
struct BusinessTemplate: Identifiable, Hashable {
    struct Item: Hashable {
        let name: String
        let category: String
        let price: Double
        let cost: Double?
        let kind: ProductKind
        let durationMinutes: Int?

        static func product(_ name: String, _ category: String, _ price: Double, cost: Double? = nil) -> Item {
            Item(name: name, category: category, price: price, cost: cost, kind: .product, durationMinutes: nil)
        }

        static func service(_ name: String, _ category: String, _ price: Double, minutes: Int, cost: Double? = nil) -> Item {
            Item(name: name, category: category, price: price, cost: cost, kind: .service, durationMinutes: minutes)
        }
    }

    let id: String
    let category: BusinessCategory
    let title: String
    let subtitle: String
    let accentColor: String
    let tagline: String
    let openingHours: String
    let items: [Item]
    let ideas: [CampaignIdea]

    func makeProducts(now: Date = .now) -> [Product] {
        items.enumerated().map { index, item in
            Product(id: UUID().uuidString, name: item.name, category: item.category, price: item.price,
                    cost: item.cost, kind: item.kind, durationMinutes: item.durationMinutes,
                    isActive: true, sortOrder: index, createdAt: now)
        }
    }
}

/// A pre-filled campaign the merchant can start from.
struct CampaignIdea: Identifiable, Hashable {
    let id: String
    let title: String
    let format: DesignFormat
    let style: DesignStyle
    let palette: DesignPaletteID
    let headline: String
    let subheadline: String
    let offerText: String
    let details: String
    let callToAction: String

    func makeCampaign(now: Date = .now) -> Campaign {
        var campaign = Campaign.blank(format: format, style: style, now: now)
        campaign.title = title
        campaign.palette = palette
        campaign.headline = headline
        campaign.subheadline = subheadline
        campaign.offerText = offerText
        campaign.details = details
        campaign.callToAction = callToAction
        return campaign
    }
}

enum TemplateLibrary {
    static func template(id: String) -> BusinessTemplate? {
        businessTemplates.first { $0.id == id }
    }

    static let commonIdeas: [CampaignIdea] = [
        CampaignIdea(id: "festival", title: "Festival offer", format: .poster, style: .festive, palette: .festive,
                     headline: "Festive Celebration", subheadline: "Celebrate with us this season",
                     offerText: "20% OFF", details: "On everything · Limited period", callToAction: "Visit us today"),
        CampaignIdea(id: "weekend", title: "Weekend special", format: .square, style: .boldOffer, palette: .brand,
                     headline: "Weekend Special", subheadline: "Saturday & Sunday only",
                     offerText: "Buy 1 Get 1", details: "On selected items", callToAction: "This weekend only"),
        CampaignIdea(id: "hoarding", title: "Shop-front hoarding", format: .banner, style: .boldOffer, palette: .brand,
                     headline: "Now Open", subheadline: "Your neighbourhood favourite",
                     offerText: "10% OFF", details: "On your first visit", callToAction: "Scan for offers"),
        CampaignIdea(id: "opening", title: "Grand opening", format: .story, style: .grandOpening, palette: .midnight,
                     headline: "Grand Opening", subheadline: "Join us for our big day",
                     offerText: "Free gift", details: "For the first 50 customers", callToAction: "See you there!"),
        CampaignIdea(id: "pricelist", title: "Price list", format: .poster, style: .priceBoard, palette: .clean,
                     headline: "Our Menu", subheadline: "", offerText: "", details: "Prices inclusive of taxes",
                     callToAction: ""),
    ]

    static let businessTemplates: [BusinessTemplate] = [
        BusinessTemplate(
            id: "cafe", category: .cafe, title: "Café & coffee shop", subtitle: "Coffee, tea, bakes and snacks",
            accentColor: "#B45309", tagline: "Freshly brewed, every day", openingHours: "Daily · 8:00 AM – 10:00 PM",
            items: [
                .product("Espresso", "Coffee", 120, cost: 30), .product("Cappuccino", "Coffee", 180, cost: 45),
                .product("Cold Coffee", "Coffee", 200, cost: 50), .product("Masala Chai", "Tea", 60, cost: 12),
                .product("Butter Croissant", "Bakes", 150, cost: 55), .product("Chocolate Brownie", "Bakes", 140, cost: 40),
                .product("Grilled Sandwich", "Food", 220, cost: 80), .product("Cookies (2 pcs)", "Bakes", 80, cost: 25),
            ],
            ideas: [
                CampaignIdea(id: "happy-hours", title: "Happy hours", format: .poster, style: .boldOffer, palette: .sunset,
                             headline: "Happy Hours", subheadline: "4 PM – 6 PM every weekday",
                             offerText: "Buy 1 Get 1", details: "On all hot coffees", callToAction: "Bring a friend!"),
            ]
        ),
        BusinessTemplate(
            id: "restaurant", category: .restaurant, title: "Restaurant & dhaba", subtitle: "Meals, thalis and takeaway",
            accentColor: "#B91C1C", tagline: "Home-style food, made fresh", openingHours: "Daily · 11:00 AM – 11:00 PM",
            items: [
                .product("Veg Thali", "Meals", 220, cost: 90), .product("Paneer Butter Masala", "Mains", 280, cost: 110),
                .product("Dal Makhani", "Mains", 220, cost: 70), .product("Chicken Biryani", "Rice", 300, cost: 120),
                .product("Butter Naan", "Breads", 50, cost: 12), .product("Gulab Jamun (2 pcs)", "Desserts", 80, cost: 25),
                .product("Fresh Lime Soda", "Drinks", 90, cost: 20),
            ],
            ideas: [
                CampaignIdea(id: "family-combo", title: "Family combo", format: .poster, style: .spotlight, palette: .brand,
                             headline: "Family Feast Combo", subheadline: "2 thalis + 2 desserts + 2 drinks",
                             offerText: "₹699", details: "Dine-in and takeaway", callToAction: "Order now"),
            ]
        ),
        BusinessTemplate(
            id: "bakery", category: .bakery, title: "Bakery & cake shop", subtitle: "Breads, pastries and custom cakes",
            accentColor: "#DB2777", tagline: "Baked fresh this morning", openingHours: "Daily · 8:00 AM – 9:00 PM",
            items: [
                .product("Sourdough Loaf", "Breads", 280, cost: 90), .product("Multigrain Bread", "Breads", 120, cost: 45),
                .product("Chocolate Truffle Pastry", "Pastries", 140, cost: 45), .product("Red Velvet Cupcake", "Pastries", 90, cost: 30),
                .product("Black Forest Cake (1 kg)", "Cakes", 900, cost: 350), .product("Cookie Box", "Cookies", 250, cost: 90),
            ],
            ideas: [
                CampaignIdea(id: "custom-cakes", title: "Custom cakes", format: .story, style: .spotlight, palette: .brand,
                             headline: "Custom Birthday Cakes", subheadline: "Your design, baked fresh",
                             offerText: "Order 2 days ahead", details: "Eggless options available", callToAction: "Call to order"),
            ]
        ),
        BusinessTemplate(
            id: "salon", category: .salon, title: "Salon & barber", subtitle: "Haircuts, grooming and beauty",
            accentColor: "#2563EB", tagline: "Look sharp, feel great", openingHours: "Tue – Sun · 10:00 AM – 8:00 PM",
            items: [
                .service("Haircut", "Hair", 300, minutes: 30), .service("Beard Trim", "Grooming", 150, minutes: 15),
                .service("Hair Spa", "Hair", 900, minutes: 45), .service("Hair Colour", "Hair", 1500, minutes: 90),
                .service("Facial", "Skin", 1200, minutes: 60), .service("Manicure", "Nails", 600, minutes: 40),
            ],
            ideas: [
                CampaignIdea(id: "weekday-offer", title: "Weekday offer", format: .square, style: .minimal, palette: .ocean,
                             headline: "Weekday Glow-Up", subheadline: "Monday to Thursday",
                             offerText: "20% OFF", details: "On all hair services", callToAction: "Book your slot"),
            ]
        ),
        BusinessTemplate(
            id: "clinic", category: .clinic, title: "Clinic & healthcare", subtitle: "Consultations and check-ups",
            accentColor: "#059669", tagline: "Caring for your family's health", openingHours: "Mon – Sat · 9:00 AM – 1:00 PM, 5:00 – 8:00 PM",
            items: [
                .service("Consultation", "Visits", 500, minutes: 15), .service("Follow-up Visit", "Visits", 300, minutes: 10),
                .service("Full Body Check-up", "Packages", 1999, minutes: 60), .service("Dressing", "Procedures", 200, minutes: 15),
                .service("Vaccination", "Procedures", 800, minutes: 15),
            ],
            ideas: [
                CampaignIdea(id: "health-camp", title: "Health check-up camp", format: .poster, style: .minimal, palette: .forest,
                             headline: "Free Health Camp", subheadline: "BP, sugar and BMI check",
                             offerText: "FREE", details: "This Sunday · 9 AM – 1 PM", callToAction: "Walk in, no appointment"),
            ]
        ),
        BusinessTemplate(
            id: "retail", category: .retail, title: "Shop & kirana", subtitle: "Groceries and daily needs",
            accentColor: "#7C3AED", tagline: "Everything you need, next door", openingHours: "Daily · 7:00 AM – 10:00 PM",
            items: [
                .product("Basmati Rice (5 kg)", "Staples", 650, cost: 560), .product("Atta (10 kg)", "Staples", 520, cost: 460),
                .product("Sunflower Oil (1 L)", "Staples", 160, cost: 138), .product("Sugar (1 kg)", "Staples", 48, cost: 42),
                .product("Tea (500 g)", "Beverages", 260, cost: 215), .product("Biscuits", "Snacks", 30, cost: 24),
                .product("Bath Soap", "Personal care", 45, cost: 36),
            ],
            ideas: [
                CampaignIdea(id: "home-delivery", title: "Free home delivery", format: .banner, style: .boldOffer, palette: .brand,
                             headline: "Free Home Delivery", subheadline: "Order on WhatsApp",
                             offerText: "FREE", details: "On orders above ₹500", callToAction: "Message us"),
            ]
        ),
        BusinessTemplate(
            id: "fitness", category: .fitness, title: "Gym & fitness studio", subtitle: "Memberships, classes and training",
            accentColor: "#EA580C", tagline: "Stronger every day", openingHours: "Mon – Sat · 6:00 AM – 10:00 PM",
            items: [
                .service("Monthly Membership", "Memberships", 1500, minutes: 0),
                .service("Quarterly Membership", "Memberships", 4000, minutes: 0),
                .service("Personal Training Session", "Training", 600, minutes: 60),
                .service("Yoga Class", "Classes", 300, minutes: 60),
                .product("Protein Shake", "Nutrition", 150, cost: 60),
            ],
            ideas: [
                CampaignIdea(id: "new-year", title: "New year membership", format: .story, style: .boldOffer, palette: .midnight,
                             headline: "New Year, New You", subheadline: "Join this month",
                             offerText: "30% OFF", details: "On quarterly memberships", callToAction: "Free trial session"),
            ]
        ),
        BusinessTemplate(
            id: "coaching", category: .coaching, title: "Coaching & tuition", subtitle: "Batches, courses and classes",
            accentColor: "#0D9488", tagline: "Learn with confidence", openingHours: "Mon – Sat · 7:00 AM – 9:00 PM",
            items: [
                .service("Monthly Batch Fee", "Batches", 2000, minutes: 0),
                .service("Crash Course", "Courses", 5000, minutes: 0),
                .service("Doubt-Clearing Session", "Sessions", 300, minutes: 60),
                .product("Study Material Set", "Material", 500, cost: 200),
            ],
            ideas: [
                CampaignIdea(id: "admissions", title: "Admissions open", format: .poster, style: .grandOpening, palette: .ocean,
                             headline: "Admissions Open", subheadline: "New batches starting soon",
                             offerText: "Early bird 15% OFF", details: "Limited seats", callToAction: "Enquire today"),
            ]
        ),
        BusinessTemplate(
            id: "blank", category: .other, title: "Start from scratch", subtitle: "Add your own products and services",
            accentColor: "#4F46E5", tagline: "", openingHours: "", items: [], ideas: []
        ),
    ]
}
