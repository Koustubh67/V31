import Foundation

/// A festival or shopping occasion with its own templates.
struct Festival: Identifiable, Hashable {
    enum When: Hashable {
        /// Same day every year.
        case fixed(month: Int, day: Int)
        /// The nth weekday of a month (1 = Sunday … 7 = Saturday).
        case nthWeekday(month: Int, weekday: Int, nth: Int)
        /// Black Friday: the day after the fourth Thursday of November.
        case dayAfterThanksgiving
        /// A day in the Islamic (Umm al-Qura) calendar. Local sighting can move it by a day.
        case islamic(month: Int, day: Int)
        /// First day of the Chinese lunar year.
        case chineseNewYear
        /// Lunisolar Hindu, Sikh and regional dates, which change every year. Listed per year in
        /// `Festivals.lunarDates`; extend that table each year.
        case lunar
    }

    let id: String
    let name: String
    let emoji: String
    /// Two colours for backgrounds, plus an accent.
    let colors: [String]
    let when: When
    /// Countries where it's celebrated. Empty means everywhere.
    let countries: Set<String>
    /// For India: the states where it's a big occasion. Empty means all of India.
    let indianStates: Set<String>
    /// Decorations to scatter on its templates.
    let stickers: [String]

    var greetingKey: String { "greeting.\(id)" }

    func isCelebrated(country: String, region: String?) -> Bool {
        if !countries.isEmpty, !countries.contains(country) { return false }
        if country == "IN", !indianStates.isEmpty {
            guard let region else { return true }
            return indianStates.contains(region)
        }
        return true
    }
}

enum Festivals {
    // Regions used below.
    private static let north: Set<String> = ["DL", "UP", "UT", "HR", "PB", "HP", "RJ", "MP", "BR", "JH", "CH", "CT", "JK", "LA", "GJ"]
    private static let east: Set<String> = ["WB", "TR", "AS", "OR", "BR", "JH"]
    private static let south: Set<String> = ["TN", "KL", "KA", "AP", "TG", "PY", "LD"]
    private static let southAsia: Set<String> = ["IN", "NP", "BD", "PK", "LK"]
    private static let diaspora: Set<String> = ["AE", "SA", "QA", "KW", "OM", "BH", "SG", "MY", "US", "GB", "CA", "AU", "NZ", "ZA", "KE"]
    private static let gulf: Set<String> = ["AE", "SA", "QA", "KW", "OM", "BH"]
    private static let muslimMajorityOrLarge: Set<String> = ["IN", "PK", "BD", "AE", "SA", "QA", "KW", "OM", "BH", "MY", "SG", "LK", "GB", "US", "CA", "ZA", "KE", "AU", "NZ"]
    private static let hinduDiaspora: Set<String> = southAsia.union(diaspora).subtracting(["PK", "SA", "QA", "KW", "OM", "BH"])

    static let all: [Festival] = [
        // Pan-Indian and Hindu
        .init(id: "diwali", name: "Diwali", emoji: "🪔", colors: ["#3B0764", "#7C2D12", "#FBBF24"], when: .lunar,
              countries: hinduDiaspora.union(["NP"]), indianStates: [], stickers: ["🪔", "✨", "🎆", "🪷"]),
        .init(id: "dhanteras", name: "Dhanteras", emoji: "🪙", colors: ["#422006", "#854D0E", "#FDE047"], when: .lunar,
              countries: ["IN", "NP"], indianStates: [], stickers: ["🪙", "🪔", "✨"]),
        .init(id: "bhaiDooj", name: "Bhai Dooj", emoji: "🪔", colors: ["#831843", "#BE185D", "#FDE68A"], when: .lunar,
              countries: ["IN", "NP"], indianStates: [], stickers: ["🪔", "🌸", "✨"]),
        .init(id: "holi", name: "Holi", emoji: "🎨", colors: ["#DB2777", "#7C3AED", "#FACC15"], when: .lunar,
              countries: hinduDiaspora, indianStates: [], stickers: ["🎨", "💦", "🌈", "🎉"]),
        .init(id: "navratri", name: "Navratri", emoji: "🪔", colors: ["#9A3412", "#DC2626", "#FDE047"], when: .lunar,
              countries: hinduDiaspora, indianStates: [], stickers: ["🪔", "🌺", "🥁", "✨"]),
        .init(id: "dussehra", name: "Dussehra", emoji: "🏹", colors: ["#7C2D12", "#EA580C", "#FDE047"], when: .lunar,
              countries: ["IN"], indianStates: [], stickers: ["🏹", "🔥", "✨"]),
        .init(id: "durgaPuja", name: "Durga Puja", emoji: "🌺", colors: ["#7F1D1D", "#DC2626", "#FBBF24"], when: .lunar,
              countries: ["IN", "BD"], indianStates: east.union(["DL", "MH", "KA"]), stickers: ["🌺", "🪔", "🥁", "✨"]),
        .init(id: "ganeshChaturthi", name: "Ganesh Chaturthi", emoji: "🌺", colors: ["#9A3412", "#F97316", "#FEF08A"], when: .lunar,
              countries: ["IN"], indianStates: ["MH", "GA", "KA", "TG", "AP", "GJ", "TN", "MP", "DH"], stickers: ["🌺", "🪷", "🪔", "✨"]),
        .init(id: "rakshaBandhan", name: "Raksha Bandhan", emoji: "🎀", colors: ["#BE123C", "#F59E0B", "#FEF3C7"], when: .lunar,
              countries: ["IN", "NP"], indianStates: [], stickers: ["🎀", "🌸", "✨", "🎁"]),
        .init(id: "janmashtami", name: "Janmashtami", emoji: "🦚", colors: ["#1E3A8A", "#0E7490", "#FDE047"], when: .lunar,
              countries: ["IN", "NP"], indianStates: [], stickers: ["🦚", "🪈", "🧈", "✨"]),
        .init(id: "mahaShivratri", name: "Maha Shivratri", emoji: "🔱", colors: ["#0F172A", "#1E40AF", "#93C5FD"], when: .lunar,
              countries: ["IN", "NP"], indianStates: [], stickers: ["🔱", "🕉️", "🌙", "✨"]),
        .init(id: "vasantPanchami", name: "Vasant Panchami", emoji: "🌼", colors: ["#CA8A04", "#FACC15", "#FFFFFF"], when: .lunar,
              countries: ["IN", "NP"], indianStates: [], stickers: ["🌼", "📚", "🪁"]),
        .init(id: "akshayaTritiya", name: "Akshaya Tritiya", emoji: "🪙", colors: ["#713F12", "#CA8A04", "#FEF9C3"], when: .lunar,
              countries: ["IN"], indianStates: [], stickers: ["🪙", "💍", "✨"]),
        .init(id: "karwaChauth", name: "Karwa Chauth", emoji: "🌕", colors: ["#7F1D1D", "#B91C1C", "#FDE68A"], when: .lunar,
              countries: ["IN"], indianStates: north, stickers: ["🌕", "🪔", "💖"]),
        .init(id: "chhath", name: "Chhath Puja", emoji: "🌅", colors: ["#9A3412", "#F59E0B", "#FEF3C7"], when: .lunar,
              countries: ["IN", "NP"], indianStates: ["BR", "JH", "UP", "DL", "WB"], stickers: ["🌅", "🪔", "🍌"]),
        .init(id: "guruNanakJayanti", name: "Guru Nanak Jayanti", emoji: "🪯", colors: ["#1E3A8A", "#EA580C", "#FDE68A"], when: .lunar,
              countries: ["IN", "GB", "CA", "AU", "US"], indianStates: [], stickers: ["🪯", "🪔", "✨"]),

        // Harvest and new year festivals by region
        .init(id: "makarSankranti", name: "Makar Sankranti", emoji: "🪁", colors: ["#0369A1", "#38BDF8", "#FDE047"], when: .fixed(month: 1, day: 14),
              countries: ["IN", "NP"], indianStates: ["MH", "GJ", "KA", "AP", "TG", "RJ", "MP", "UP", "BR", "GA", "OR", "UT", "DH"], stickers: ["🪁", "☀️", "🌾"]),
        .init(id: "pongal", name: "Pongal", emoji: "🌾", colors: ["#9A3412", "#EAB308", "#FEF9C3"], when: .fixed(month: 1, day: 15),
              countries: ["IN", "LK", "SG", "MY"], indianStates: ["TN", "PY"], stickers: ["🌾", "🍚", "☀️", "🐄"]),
        .init(id: "lohri", name: "Lohri", emoji: "🔥", colors: ["#7C2D12", "#EA580C", "#FEF08A"], when: .fixed(month: 1, day: 13),
              countries: ["IN", "CA", "GB"], indianStates: ["PB", "HR", "DL", "HP", "CH", "JK"], stickers: ["🔥", "🌾", "🥁"]),
        .init(id: "baisakhi", name: "Baisakhi", emoji: "🌾", colors: ["#854D0E", "#EAB308", "#FEF3C7"], when: .fixed(month: 4, day: 14),
              countries: ["IN", "CA", "GB"], indianStates: ["PB", "HR", "DL", "CH", "HP"], stickers: ["🌾", "🥁", "✨"]),
        .init(id: "gudiPadwa", name: "Gudi Padwa", emoji: "🚩", colors: ["#9A3412", "#F97316", "#FEF3C7"], when: .lunar,
              countries: ["IN"], indianStates: ["MH", "GA"], stickers: ["🚩", "🌼", "✨"]),
        .init(id: "ugadi", name: "Ugadi", emoji: "🥭", colors: ["#166534", "#EAB308", "#FEF9C3"], when: .lunar,
              countries: ["IN"], indianStates: ["KA", "AP", "TG"], stickers: ["🥭", "🌼", "🍃"]),
        .init(id: "onam", name: "Onam", emoji: "🌼", colors: ["#14532D", "#CA8A04", "#FEF9C3"], when: .lunar,
              countries: ["IN", "AE", "QA", "OM", "KW", "BH", "SA"], indianStates: ["KL", "LD"], stickers: ["🌼", "🛶", "🍌", "🌸"]),
        .init(id: "vishu", name: "Vishu", emoji: "🌼", colors: ["#854D0E", "#EAB308", "#FEF9C3"], when: .fixed(month: 4, day: 14),
              countries: ["IN", "AE"], indianStates: ["KL"], stickers: ["🌼", "🪔", "🥭"]),
        .init(id: "puthandu", name: "Tamil New Year", emoji: "🌸", colors: ["#9D174D", "#F59E0B", "#FEF3C7"], when: .fixed(month: 4, day: 14),
              countries: ["IN", "LK", "SG", "MY"], indianStates: ["TN", "PY"], stickers: ["🌸", "🥭", "🪔"]),
        .init(id: "poilaBoishakh", name: "Bengali New Year", emoji: "🌸", colors: ["#B91C1C", "#FFFFFF", "#FDE047"], when: .fixed(month: 4, day: 14),
              countries: ["IN", "BD"], indianStates: ["WB", "TR", "AS"], stickers: ["🌸", "🐟", "🪔"]),
        .init(id: "bihu", name: "Bihu", emoji: "🥁", colors: ["#7F1D1D", "#D97706", "#FEF3C7"], when: .fixed(month: 4, day: 14),
              countries: ["IN"], indianStates: ["AS", "AR"], stickers: ["🥁", "🌾", "🌸"]),

        // National days
        .init(id: "republicDay", name: "Republic Day", emoji: "🇮🇳", colors: ["#EA580C", "#FFFFFF", "#15803D"], when: .fixed(month: 1, day: 26),
              countries: ["IN"], indianStates: [], stickers: ["🇮🇳", "✨"]),
        .init(id: "independenceDayIN", name: "Independence Day", emoji: "🇮🇳", colors: ["#EA580C", "#FFFFFF", "#15803D"], when: .fixed(month: 8, day: 15),
              countries: ["IN"], indianStates: [], stickers: ["🇮🇳", "🎉", "✨"]),
        .init(id: "pakistanIndependenceDay", name: "Independence Day", emoji: "🇵🇰", colors: ["#14532D", "#16A34A", "#FFFFFF"], when: .fixed(month: 8, day: 14),
              countries: ["PK"], indianStates: [], stickers: ["🇵🇰", "🌙", "✨"]),
        .init(id: "bangladeshVictoryDay", name: "Victory Day", emoji: "🇧🇩", colors: ["#14532D", "#16A34A", "#DC2626"], when: .fixed(month: 12, day: 16),
              countries: ["BD"], indianStates: [], stickers: ["🇧🇩", "✨"]),
        .init(id: "bangladeshIndependenceDay", name: "Independence Day", emoji: "🇧🇩", colors: ["#14532D", "#16A34A", "#DC2626"], when: .fixed(month: 3, day: 26),
              countries: ["BD"], indianStates: [], stickers: ["🇧🇩", "✨"]),
        .init(id: "uaeNationalDay", name: "UAE National Day", emoji: "🇦🇪", colors: ["#14532D", "#16A34A", "#DC2626"], when: .fixed(month: 12, day: 2),
              countries: ["AE"], indianStates: [], stickers: ["🇦🇪", "✨", "🎉"]),
        .init(id: "saudiNationalDay", name: "Saudi National Day", emoji: "🇸🇦", colors: ["#14532D", "#15803D", "#FFFFFF"], when: .fixed(month: 9, day: 23),
              countries: ["SA"], indianStates: [], stickers: ["🇸🇦", "✨", "🎉"]),

        // Nepal
        .init(id: "dashain", name: "Dashain", emoji: "🪁", colors: ["#7F1D1D", "#DC2626", "#FDE68A"], when: .lunar,
              countries: ["NP"], indianStates: [], stickers: ["🪁", "🌺", "✨"]),
        .init(id: "tihar", name: "Tihar", emoji: "🪔", colors: ["#3B0764", "#9A3412", "#FBBF24"], when: .lunar,
              countries: ["NP"], indianStates: [], stickers: ["🪔", "🌼", "✨"]),
        .init(id: "nepaliNewYear", name: "Nepali New Year", emoji: "🎉", colors: ["#991B1B", "#1D4ED8", "#FFFFFF"], when: .fixed(month: 4, day: 14),
              countries: ["NP"], indianStates: [], stickers: ["🎉", "🌸", "✨"]),

        // Islamic
        .init(id: "ramadan", name: "Ramadan", emoji: "🌙", colors: ["#0F172A", "#134E4A", "#FCD34D"], when: .islamic(month: 9, day: 1),
              countries: muslimMajorityOrLarge, indianStates: [], stickers: ["🌙", "🏮", "✨", "🕌"]),
        .init(id: "eidAlFitr", name: "Eid al-Fitr", emoji: "🌙", colors: ["#064E3B", "#0F766E", "#FDE68A"], when: .islamic(month: 10, day: 1),
              countries: muslimMajorityOrLarge, indianStates: [], stickers: ["🌙", "🕌", "✨", "🏮"]),
        .init(id: "eidAlAdha", name: "Eid al-Adha", emoji: "🕌", colors: ["#1E3A8A", "#0F766E", "#FDE68A"], when: .islamic(month: 12, day: 10),
              countries: muslimMajorityOrLarge, indianStates: [], stickers: ["🕌", "🌙", "✨"]),

        // Global
        .init(id: "christmas", name: "Christmas", emoji: "🎄", colors: ["#14532D", "#B91C1C", "#FDE68A"], when: .fixed(month: 12, day: 25),
              countries: [], indianStates: [], stickers: ["🎄", "🎁", "⭐️", "❄️"]),
        .init(id: "newYear", name: "New Year", emoji: "🎉", colors: ["#0F172A", "#4C1D95", "#FCD34D"], when: .fixed(month: 1, day: 1),
              countries: [], indianStates: [], stickers: ["🎉", "🥳", "✨", "🎆"]),
        .init(id: "valentinesDay", name: "Valentine's Day", emoji: "💖", colors: ["#9F1239", "#E11D48", "#FFE4E6"], when: .fixed(month: 2, day: 14),
              countries: [], indianStates: [], stickers: ["💖", "🌹", "💝"]),
        .init(id: "womensDay", name: "Women's Day", emoji: "💐", colors: ["#6B21A8", "#DB2777", "#FCE7F3"], when: .fixed(month: 3, day: 8),
              countries: [], indianStates: [], stickers: ["💐", "🌷", "✨"]),
        .init(id: "mothersDay", name: "Mother's Day", emoji: "💐", colors: ["#BE185D", "#F472B6", "#FFF1F2"], when: .nthWeekday(month: 5, weekday: 1, nth: 2),
              countries: ["IN", "US", "CA", "AU", "NZ", "SG", "MY", "PK", "BD", "LK", "ZA", "KE", "NP"], indianStates: [], stickers: ["💐", "🌷", "💖"]),
        .init(id: "fathersDay", name: "Father's Day", emoji: "👔", colors: ["#1E3A8A", "#0369A1", "#E0F2FE"], when: .nthWeekday(month: 6, weekday: 1, nth: 3),
              countries: ["IN", "US", "CA", "GB", "SG", "MY", "PK", "BD", "LK", "ZA", "KE", "AE"], indianStates: [], stickers: ["👔", "🏆", "💙"]),
        .init(id: "halloween", name: "Halloween", emoji: "🎃", colors: ["#1C1917", "#EA580C", "#FDBA74"], when: .fixed(month: 10, day: 31),
              countries: ["US", "CA", "GB", "AU", "NZ"], indianStates: [], stickers: ["🎃", "👻", "🦇"]),
        .init(id: "thanksgiving", name: "Thanksgiving", emoji: "🦃", colors: ["#7C2D12", "#C2410C", "#FED7AA"], when: .nthWeekday(month: 11, weekday: 5, nth: 4),
              countries: ["US"], indianStates: [], stickers: ["🦃", "🍂", "🥧"]),
        .init(id: "blackFriday", name: "Black Friday", emoji: "🛍️", colors: ["#000000", "#18181B", "#FACC15"], when: .dayAfterThanksgiving,
              countries: ["US", "CA", "GB", "AU", "NZ", "AE", "SA", "IN", "ZA", "KE", "SG", "MY"], indianStates: [], stickers: ["🛍️", "🏷️", "⚡️"]),
        .init(id: "chineseNewYear", name: "Chinese New Year", emoji: "🧧", colors: ["#7F1D1D", "#DC2626", "#FDE047"], when: .chineseNewYear,
              countries: ["SG", "MY", "US", "CA", "AU", "NZ", "GB"], indianStates: [], stickers: ["🧧", "🏮", "🐉", "✨"]),
    ]

    /// Dates of lunisolar festivals, which move every year. These need checking against a
    /// panchang (or a calendar for Nepal) and adding to each year; a festival with no date for a
    /// year still has its templates, it just doesn't appear under "Coming up".
    ///
    /// Checked in December 2026 against drikpanchang.com (New Delhi; Kolkata for Durga Puja,
    /// Kathmandu for Nepal), the Government of India holiday lists for 2026 and 2027 and Hamro
    /// Patro. Durga Puja is Maha Saptami in Bengal. Not yet final: Dashain and Tihar 2027 (Nepal's
    /// 2084 BS calendar comes out in spring 2027) and Holi 2027 (the GoI list says 23 March, most
    /// panchangs say 22 March).
    static let lunarDates: [String: [String]] = [
        "diwali": ["2026-11-08", "2027-10-29"],
        "dhanteras": ["2026-11-06", "2027-10-27"],
        "bhaiDooj": ["2026-11-11", "2027-10-31"],
        "holi": ["2026-03-04", "2027-03-22"],
        "navratri": ["2026-10-11", "2027-09-30"],
        "dussehra": ["2026-10-20", "2027-10-09"],
        "durgaPuja": ["2026-10-18", "2027-10-06"],
        "ganeshChaturthi": ["2026-09-14", "2027-09-04"],
        "rakshaBandhan": ["2026-08-28", "2027-08-17"],
        "janmashtami": ["2026-09-04", "2027-08-25"],
        "mahaShivratri": ["2026-02-15", "2027-03-06"],
        "vasantPanchami": ["2026-01-23", "2027-02-11"],
        "akshayaTritiya": ["2026-04-19", "2027-05-09"],
        "karwaChauth": ["2026-10-29", "2027-10-18"],
        "chhath": ["2026-11-15", "2027-11-04"],
        "guruNanakJayanti": ["2026-11-24", "2027-11-14"],
        "gudiPadwa": ["2026-03-19", "2027-04-07"],
        "ugadi": ["2026-03-19", "2027-04-07"],
        "onam": ["2026-08-26", "2027-09-12"],
        "dashain": ["2026-10-21", "2027-10-10"],
        "tihar": ["2026-11-08", "2027-10-29"],
    ]

    static func festival(_ id: String?) -> Festival? {
        guard let id else { return nil }
        return all.first { $0.id == id }
    }

    /// The festival's next date on or after the start of `date`'s day, if known.
    static func nextDate(of festival: Festival, from date: Date = .now, calendar: Calendar = .current) -> Date? {
        let today = calendar.startOfDay(for: date)
        let year = calendar.component(.year, from: today)
        for candidateYear in year...(year + 1) {
            if let day = self.date(of: festival, year: candidateYear, calendar: calendar), day >= today {
                return day
            }
        }
        return nil
    }

    /// The festival's date in a Gregorian year.
    static func date(of festival: Festival, year: Int, calendar: Calendar = .current) -> Date? {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        switch festival.when {
        case .fixed(let month, let day):
            return gregorian.date(from: DateComponents(year: year, month: month, day: day))
        case .nthWeekday(let month, let weekday, let nth):
            return gregorian.date(from: DateComponents(year: year, month: month, weekday: weekday, weekdayOrdinal: nth))
        case .dayAfterThanksgiving:
            return gregorian.date(from: DateComponents(year: year, month: 11, weekday: 5, weekdayOrdinal: 4))
                .flatMap { gregorian.date(byAdding: .day, value: 1, to: $0) }
        case .islamic(let month, let day):
            return islamicDate(month: month, day: day, gregorianYear: year, calendar: gregorian)
        case .chineseNewYear:
            return chineseNewYear(gregorianYear: year, calendar: gregorian)
        case .lunar:
            let prefix = "\(year)-"
            guard let text = lunarDates[festival.id]?.first(where: { $0.hasPrefix(prefix) }) else { return nil }
            let parts = text.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3 else { return nil }
            return gregorian.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        }
    }

    /// The Gregorian date in `gregorianYear` of an Islamic month and day (it falls about 11 days
    /// earlier each year, so it's found by checking the Islamic years that overlap).
    private static func islamicDate(month: Int, day: Int, gregorianYear: Int, calendar: Calendar) -> Date? {
        var islamic = Calendar(identifier: .islamicUmmAlQura)
        islamic.timeZone = calendar.timeZone
        guard let januaryFirst = calendar.date(from: DateComponents(year: gregorianYear, month: 1, day: 1)) else { return nil }
        let islamicYear = islamic.component(.year, from: januaryFirst)
        for year in islamicYear...(islamicYear + 1) {
            if let date = islamic.date(from: DateComponents(year: year, month: month, day: day)),
               calendar.component(.year, from: date) == gregorianYear {
                return calendar.startOfDay(for: date)
            }
        }
        return nil
    }

    private static func chineseNewYear(gregorianYear: Int, calendar: Calendar) -> Date? {
        var chinese = Calendar(identifier: .chinese)
        chinese.timeZone = calendar.timeZone
        guard let midYear = calendar.date(from: DateComponents(year: gregorianYear, month: 6, day: 1)) else { return nil }
        let era = chinese.component(.era, from: midYear)
        let year = chinese.component(.year, from: midYear)
        guard let date = chinese.date(from: DateComponents(era: era, year: year, month: 1, day: 1)) else { return nil }
        return calendar.startOfDay(for: date)
    }

    /// Festivals celebrated where the business is, coming up within `days`, soonest first.
    static func upcoming(country: String, region: String?, from date: Date = .now, within days: Int = 75,
                         calendar: Calendar = .current) -> [(festival: Festival, date: Date)] {
        let limit = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: date)) ?? date
        return all
            .filter { $0.isCelebrated(country: country, region: region) }
            .compactMap { festival in nextDate(of: festival, from: date, calendar: calendar).map { (festival, $0) } }
            .filter { $0.1 <= limit }
            .sorted { $0.1 < $1.1 }
    }

    /// Every festival celebrated where the business is, by next date (those without one last).
    static func celebrated(country: String, region: String?, from date: Date = .now) -> [Festival] {
        let list = all.filter { $0.isCelebrated(country: country, region: region) }
        return list.sorted {
            let a = nextDate(of: $0, from: date) ?? .distantFuture
            let b = nextDate(of: $1, from: date) ?? .distantFuture
            return a < b
        }
    }
}
