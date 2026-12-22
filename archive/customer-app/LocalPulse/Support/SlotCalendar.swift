import Foundation

/// Generates bookable days and time slots from a business's `BookingConfig`,
/// in the business's own time zone.
struct SlotCalendar {
    let config: BookingConfig
    let calendar: Calendar
    /// Slots starting sooner than this are not offered.
    var minimumLeadTime: TimeInterval = 15 * 60

    init(config: BookingConfig, timeZone: TimeZone) {
        self.config = config
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = Locale(identifier: "en_US_POSIX")
        self.calendar = calendar
    }

    /// Start-of-day dates for the next `daysAhead` days, skipping closed weekdays.
    func bookableDays(from now: Date) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return (0..<config.daysAhead).compactMap { offset -> Date? in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
            let weekday = calendar.component(.weekday, from: day)
            guard !config.closedWeekdays.contains(weekday) else { return nil }
            // Drop today if every slot has already passed.
            if offset == 0, slots(on: day, now: now).isEmpty { return nil }
            return day
        }
    }

    /// All slots on `day` that start after `now` plus the lead time.
    func slots(on day: Date, now: Date) -> [TimeSlot] {
        guard let open = Self.minutes(from: config.openTime),
              let close = Self.minutes(from: config.closeTime),
              close > open else { return [] }
        let step = max(5, config.slotMinutes)
        let startOfDay = calendar.startOfDay(for: day)
        let dateKey = dateKey(for: startOfDay)
        let earliest = now.addingTimeInterval(minimumLeadTime)

        return stride(from: open, through: close - step, by: step).compactMap { minute -> TimeSlot? in
            guard let start = calendar.date(byAdding: .minute, value: minute, to: startOfDay),
                  start >= earliest else { return nil }
            let timeKey = String(format: "%02d%02d", minute / 60, minute % 60)
            return TimeSlot(dateKey: dateKey, timeKey: timeKey, start: start)
        }
    }

    func dateKey(for date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// "09:30" → 570
    static func minutes(from time: String) -> Int? {
        let parts = time.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0...24).contains(hour), (0..<60).contains(minute) else { return nil }
        return hour * 60 + minute
    }
}
