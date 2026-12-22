import XCTest
@testable import Riberta

/// Festival dates and where each festival is celebrated decide what "Coming up" shows.
final class FestivalTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return calendar
    }()

    private func festival(_ id: String) throws -> Festival {
        try XCTUnwrap(Festivals.festival(id), "No festival \(id)")
    }

    private func day(_ text: String) -> Date {
        let parts = text.split(separator: "-").map { Int($0)! }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))!
    }

    private func assertDate(_ id: String, _ year: Int, _ expected: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let date = try XCTUnwrap(Festivals.date(of: festival(id), year: year, calendar: calendar), "\(id) \(year)", file: file, line: line)
        XCTAssertEqual(date, day(expected), "\(id) \(year)", file: file, line: line)
    }

    func testFixedDates() throws {
        try assertDate("christmas", 2026, "2026-12-25")
        try assertDate("newYear", 2027, "2027-01-01")
        try assertDate("pongal", 2027, "2027-01-15")
        try assertDate("uaeNationalDay", 2026, "2026-12-02")
    }

    func testWeekdayRules() throws {
        try assertDate("mothersDay", 2027, "2027-05-09")      // 2nd Sunday of May
        try assertDate("fathersDay", 2027, "2027-06-20")      // 3rd Sunday of June
        try assertDate("thanksgiving", 2026, "2026-11-26")    // 4th Thursday of November
        try assertDate("blackFriday", 2026, "2026-11-27")     // the day after
        try assertDate("blackFriday", 2027, "2027-11-26")
    }

    func testChineseNewYear() throws {
        try assertDate("chineseNewYear", 2026, "2026-02-17")
        try assertDate("chineseNewYear", 2027, "2027-02-06")
    }

    func testIslamicDates() throws {
        // Umm al-Qura calendar (Saudi Arabia). Local moon sighting can move these by a day.
        try assertDate("ramadan", 2026, "2026-02-18")
        try assertDate("eidAlFitr", 2026, "2026-03-20")
        try assertDate("eidAlAdha", 2026, "2026-05-27")
        let fitr = try XCTUnwrap(Festivals.date(of: festival("eidAlFitr"), year: 2027, calendar: calendar))
        let adha = try XCTUnwrap(Festivals.date(of: festival("eidAlAdha"), year: 2027, calendar: calendar))
        XCTAssertEqual(calendar.component(.month, from: fitr), 3)
        XCTAssertEqual(calendar.dateComponents([.day], from: fitr, to: adha).day ?? 0, 69, accuracy: 1)
    }

    /// The lunisolar table is typed in by hand, so check it's well-formed and plausible.
    func testLunarDateTableIsWellFormed() throws {
        let lunar = Set(Festivals.all.filter { $0.when == .lunar }.map(\.id))
        XCTAssertEqual(Set(Festivals.lunarDates.keys), lunar, "Every lunar festival has dates, and every entry is a lunar festival")
        // Rough months, to catch typos.
        let months: [String: ClosedRange<Int>] = [
            "diwali": 10...11, "dhanteras": 10...11, "bhaiDooj": 10...11, "tihar": 10...11, "holi": 2...3,
            "navratri": 9...10, "dussehra": 9...10, "durgaPuja": 9...10, "dashain": 9...10, "ganeshChaturthi": 8...9,
            "rakshaBandhan": 8...8, "janmashtami": 8...9, "mahaShivratri": 2...3, "vasantPanchami": 1...2,
            "akshayaTritiya": 4...5, "karwaChauth": 10...11, "chhath": 10...11, "guruNanakJayanti": 11...11,
            "gudiPadwa": 3...4, "ugadi": 3...4, "onam": 8...9,
        ]
        for (id, dates) in Festivals.lunarDates {
            XCTAssertEqual(dates, dates.sorted(), "\(id): keep the dates in order")
            XCTAssertEqual(Set(dates.map { $0.prefix(4) }).count, dates.count, "\(id): one date per year")
            for text in dates {
                let parts = text.split(separator: "-").compactMap { Int($0) }
                XCTAssertEqual(parts.count, 3, "\(id): \(text) isn't YYYY-MM-DD")
                guard parts.count == 3 else { continue }
                XCTAssertNotNil(calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])))
                if let range = months[id] { XCTAssertTrue(range.contains(parts[1]), "\(id) on \(text)?") }
            }
        }
        // Related days line up.
        for year in [2026, 2027] {
            let diwali = try XCTUnwrap(Festivals.date(of: festival("diwali"), year: year, calendar: calendar))
            let dhanteras = try XCTUnwrap(Festivals.date(of: festival("dhanteras"), year: year, calendar: calendar))
            let dussehra = try XCTUnwrap(Festivals.date(of: festival("dussehra"), year: year, calendar: calendar))
            let navratri = try XCTUnwrap(Festivals.date(of: festival("navratri"), year: year, calendar: calendar))
            XCTAssertEqual(calendar.dateComponents([.day], from: dhanteras, to: diwali).day, 2, "\(year): Dhanteras is 2 days before Diwali")
            XCTAssertEqual(calendar.dateComponents([.day], from: navratri, to: dussehra).day ?? 0, 9, accuracy: 1, "\(year): Navratri → Dussehra")
            XCTAssertEqual(calendar.dateComponents([.day], from: dussehra, to: diwali).day ?? 0, 20, accuracy: 1, "\(year): Dussehra → Diwali")
        }
    }

    /// Fails once the table has run out, as a reminder to add next year's dates.
    func testLunarDatesAreKnownForTheComingYear() throws {
        for festival in Festivals.all where festival.when == .lunar {
            XCTAssertNotNil(Festivals.nextDate(of: festival, calendar: calendar),
                            "\(festival.name) has no upcoming date: add next year's to Festivals.lunarDates")
        }
    }

    func testWhereFestivalsAreCelebrated() throws {
        XCTAssertTrue(try festival("pongal").isCelebrated(country: "IN", region: "TN"))
        XCTAssertFalse(try festival("pongal").isCelebrated(country: "IN", region: "MH"))
        XCTAssertTrue(try festival("pongal").isCelebrated(country: "IN", region: nil), "No state chosen: show it")
        XCTAssertTrue(try festival("gudiPadwa").isCelebrated(country: "IN", region: "MH"))
        XCTAssertFalse(try festival("gudiPadwa").isCelebrated(country: "IN", region: "KA"))
        XCTAssertTrue(try festival("ugadi").isCelebrated(country: "IN", region: "KA"))
        XCTAssertTrue(try festival("diwali").isCelebrated(country: "IN", region: "KL"))
        XCTAssertTrue(try festival("diwali").isCelebrated(country: "GB", region: nil))
        XCTAssertFalse(try festival("diwali").isCelebrated(country: "SA", region: nil))
        XCTAssertTrue(try festival("eidAlFitr").isCelebrated(country: "AE", region: nil))
        XCTAssertTrue(try festival("dashain").isCelebrated(country: "NP", region: nil))
        XCTAssertFalse(try festival("dashain").isCelebrated(country: "IN", region: "MH"))
        XCTAssertTrue(try festival("christmas").isCelebrated(country: "KE", region: nil))
        XCTAssertFalse(try festival("thanksgiving").isCelebrated(country: "IN", region: "MH"))
        XCTAssertTrue(try festival("onam").isCelebrated(country: "AE", region: nil), "Gulf Malayali shops")
    }

    func testComingUpForAShopInPune() throws {
        let upcoming = Festivals.upcoming(country: "IN", region: "MH", from: day("2026-12-16"), within: 75, calendar: calendar)
        let ids = upcoming.map(\.festival.id)
        XCTAssertEqual(upcoming.map(\.date), upcoming.map(\.date).sorted(), "Soonest first")
        XCTAssertEqual(ids.first, "christmas")
        XCTAssertTrue(ids.contains("newYear"))
        XCTAssertTrue(ids.contains("makarSankranti"))
        XCTAssertTrue(ids.contains("republicDay"))
        XCTAssertFalse(ids.contains("pongal"), "Tamil Nadu's harvest festival isn't shown in Maharashtra")
        XCTAssertFalse(ids.contains("thanksgiving"))
        XCTAssertTrue(upcoming.allSatisfy { $0.date >= day("2026-12-16") && $0.date <= day("2027-03-01") })
    }

    func testFestivalsOnTheDayItselfStillShow() throws {
        let upcoming = Festivals.upcoming(country: "IN", region: "MH", from: day("2026-12-25").addingTimeInterval(15 * 3600),
                                          within: 10, calendar: calendar)
        XCTAssertEqual(upcoming.first?.festival.id, "christmas")
    }

    func testEveryFestivalIsWellFormed() {
        let countries = Set((Regions.countries + [Regions.elsewhere]).map(\.code))
        let states = Set(Regions.india.regions.map(\.code))
        XCTAssertEqual(Set(Festivals.all.map(\.id)).count, Festivals.all.count, "Festival IDs are unique")
        for festival in Festivals.all {
            XCTAssertEqual(festival.colors.count, 3, festival.id)
            XCTAssertTrue(festival.colors.allSatisfy(HexColor.isValid), festival.id)
            XCTAssertFalse(festival.stickers.isEmpty, festival.id)
            XCTAssertTrue(festival.countries.isSubset(of: countries), "\(festival.id): \(festival.countries.subtracting(countries))")
            XCTAssertTrue(festival.indianStates.isSubset(of: states), "\(festival.id): \(festival.indianStates.subtracting(states))")
            XCTAssertNotNil(festival.id.range(of: #"^[A-Za-z]{1,40}$"#, options: .regularExpression), "\(festival.id) must fit in a template ID")
        }
    }
}
