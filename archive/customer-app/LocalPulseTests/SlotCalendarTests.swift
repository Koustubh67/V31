import XCTest
@testable import LocalPulse

final class SlotCalendarTests: XCTestCase {
    private let kolkata = TimeZone(identifier: "Asia/Kolkata")!

    private func config(open: String = "10:00", close: String = "12:00", step: Int = 30,
                        daysAhead: Int = 7, closed: [Int] = []) -> BookingConfig {
        BookingConfig(openTime: open, closeTime: close, slotMinutes: step, daysAhead: daysAhead,
                      closedWeekdays: closed, services: [])
    }

    /// 2026-12-14 (a Monday) at the given local time in Kolkata.
    private func date(hour: Int, minute: Int = 0, day: Int = 14) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = kolkata
        return calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func testSlotsCoverOpeningHoursWithFinalSlotEndingAtClose() {
        let calendar = SlotCalendar(config: config(), timeZone: kolkata)
        let slots = calendar.slots(on: date(hour: 0, day: 15), now: date(hour: 8))

        XCTAssertEqual(slots.map(\.timeKey), ["1000", "1030", "1100", "1130"])
        XCTAssertEqual(slots.first?.dateKey, "2026-12-15")
    }

    func testPastSlotsAndLeadTimeAreExcludedToday() {
        let calendar = SlotCalendar(config: config(), timeZone: kolkata)
        // 10:20 now + 15 min lead → first offered slot is 11:00.
        let slots = calendar.slots(on: date(hour: 0), now: date(hour: 10, minute: 20))
        XCTAssertEqual(slots.map(\.timeKey), ["1100", "1130"])
    }

    func testClosedWeekdaysAndFinishedTodayAreSkipped() {
        // Closed Tuesdays (weekday 3). It's Monday 13:00, after closing.
        let calendar = SlotCalendar(config: config(daysAhead: 4, closed: [3]), timeZone: kolkata)
        let days = calendar.bookableDays(from: date(hour: 13))
        XCTAssertEqual(days.map(calendar.dateKey(for:)), ["2026-12-16", "2026-12-17"])
    }

    func testSlotIdMatchesFirestoreRuleFormat() {
        let slot = TimeSlot(dateKey: "2026-12-15", timeKey: "1030", start: date(hour: 10, minute: 30, day: 15))
        XCTAssertEqual(slot.slotId(businessId: "fade-factory"), "fade-factory_2026-12-15_1030")
    }

    func testMalformedHoursProduceNoSlots() {
        let calendar = SlotCalendar(config: config(open: "nine", close: "12:00"), timeZone: kolkata)
        XCTAssertTrue(calendar.slots(on: date(hour: 0, day: 15), now: date(hour: 8)).isEmpty)
    }
}
