import Foundation
import Observation
import SwiftData

@Observable
@MainActor
final class BookingViewModel {
    let business: Business
    let config: BookingConfig
    private let slotCalendar: SlotCalendar

    var selectedService: BookableService?
    private(set) var days: [Date] = []
    var selectedDay: Date?
    private(set) var slots: [TimeSlot] = []
    private(set) var takenTimes: Set<String> = []
    var selectedSlot: TimeSlot?
    private(set) var slotsState: LoadState = .idle

    init(business: Business, config: BookingConfig) {
        self.business = business
        self.config = config
        slotCalendar = SlotCalendar(config: config, timeZone: business.resolvedTimeZone)
        selectedService = config.services.first
        refreshDays()
    }

    var calendar: Calendar { slotCalendar.calendar }

    func refreshDays(now: Date = .now) {
        days = slotCalendar.bookableDays(from: now)
        if let selectedDay, days.contains(selectedDay) { return }
        selectedDay = days.first
    }

    func isTaken(_ slot: TimeSlot) -> Bool { takenTimes.contains(slot.timeKey) }

    /// Loads which slots are taken for the selected day (server read, no listeners).
    func loadSlots(using service: any LocalPulseService) async {
        refreshDays()
        guard let day = selectedDay else {
            slots = []
            slotsState = .loaded
            return
        }
        slots = slotCalendar.slots(on: day, now: .now)
        slotsState = .loading
        do {
            takenTimes = try await service.bookedTimes(businessId: business.id, dateKey: slotCalendar.dateKey(for: day))
            if let selectedSlot, isTaken(selectedSlot) || !slots.contains(selectedSlot) { self.selectedSlot = nil }
            slotsState = .loaded
        } catch {
            slotsState = .failed(error.customerMessage)
        }
    }

    func book(
        name rawName: String,
        phone rawPhone: String,
        using service: any LocalPulseService,
        context: ModelContext
    ) async throws -> LocalBooking {
        guard let serviceChoice = selectedService else {
            throw LocalPulseError.invalidInput("Please choose a service.")
        }
        guard let slot = selectedSlot, slot.start > .now else {
            throw LocalPulseError.invalidInput("Please choose a time.")
        }
        guard let name = InputRules.cleanedName(rawName) else {
            throw LocalPulseError.invalidInput("Please enter your name (up to \(InputRules.maxNameLength) characters).")
        }
        guard let phone = InputRules.cleanedPhone(rawPhone) else {
            throw LocalPulseError.invalidInput("Please enter a valid phone number so \(business.name) can reach you.")
        }

        let draft = BookingDraft(
            bookingId: UUID().uuidString,
            businessId: business.id,
            businessName: business.name,
            service: serviceChoice,
            slot: slot,
            customerName: name,
            customerPhone: phone
        )
        do {
            try await service.book(draft)
        } catch LocalPulseError.slotTaken {
            takenTimes.insert(slot.timeKey)
            selectedSlot = nil
            throw LocalPulseError.slotTaken
        }

        let booking = LocalBooking(draft: draft, address: business.address, accentColor: business.accentColor)
        context.insert(booking)
        LoyaltyLedger.ensureCard(for: business, in: context)
        try? context.save()
        takenTimes.insert(slot.timeKey)
        selectedSlot = nil
        return booking
    }
}
