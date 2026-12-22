import SwiftUI
import SwiftData

struct BookingSection: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var context
    @AppStorage(CustomerProfileKey.name) private var customerName = ""
    @AppStorage(CustomerProfileKey.phone) private var customerPhone = ""
    @State private var model: BookingViewModel
    @State private var isBooking = false
    @State private var errorMessage: String?
    @State private var confirmed: LocalBooking?

    init(business: Business, config: BookingConfig) {
        _model = State(initialValue: BookingViewModel(business: business, config: config))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if let confirmed {
                BookingConfirmation(booking: confirmed) { self.confirmed = nil }
            } else if model.config.services.isEmpty {
                ContentUnavailableView("Bookings opening soon", systemImage: "calendar",
                                       description: Text("\(model.business.name) hasn't listed any services yet."))
            } else {
                servicePicker
                dayPicker
                slotGrid
                detailsForm
            }
        }
        .task(id: model.selectedDay) { await model.loadSlots(using: environment.service) }
        .errorAlert("Booking not completed", message: $errorMessage)
    }

    private var servicePicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: "Choose a service")
            VStack(spacing: 0) {
                ForEach(model.config.services) { service in
                    Button { model.selectedService = service } label: {
                        HStack {
                            Image(systemName: model.selectedService == service ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(.tint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(service.name).font(.headline).foregroundStyle(.primary)
                                Text("\(service.durationMinutes) min").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(service.price.currency(model.business.currency))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                        }
                        .padding(14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(model.selectedService == service ? .isSelected : [])
                    if service != model.config.services.last { Divider().padding(.leading, 14) }
                }
            }
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private var dayPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: "Pick a day")
            if model.days.isEmpty {
                Text("No days available to book right now.").foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(model.days, id: \.self) { day in
                            let isSelected = model.selectedDay == day
                            Button { model.selectedDay = day } label: {
                                VStack(spacing: 2) {
                                    Text(day.formatted(Date.FormatStyle(timeZone: model.calendar.timeZone).weekday(.abbreviated)))
                                        .font(.caption)
                                    Text(day.formatted(Date.FormatStyle(timeZone: model.calendar.timeZone).day()))
                                        .font(.title3.weight(.bold))
                                }
                                .frame(width: 54, height: 62)
                                .foregroundStyle(isSelected ? Color.white : Color.primary)
                                .background(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)),
                                            in: RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(day.formatted(Date.FormatStyle(date: .complete, timeZone: model.calendar.timeZone)))
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var slotGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeading(title: "Pick a time")
                if model.slotsState == .loading { ProgressView() }
            }
            if case .failed(let message) = model.slotsState {
                Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                Button("Retry") { Task { await model.loadSlots(using: environment.service) } }
            } else if model.slots.isEmpty {
                Text("No times left on this day.").foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 8)], spacing: 8) {
                    ForEach(model.slots) { slot in
                        let taken = model.isTaken(slot)
                        let isSelected = model.selectedSlot == slot
                        Button { model.selectedSlot = slot } label: {
                            Text(slot.start.formatted(Date.FormatStyle(timeZone: model.calendar.timeZone).hour().minute()))
                                .font(.subheadline.weight(.semibold))
                                .strikethrough(taken)
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .foregroundStyle(isSelected ? Color.white : (taken ? Color.secondary : Color.primary))
                                .background(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)),
                                            in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .disabled(taken || model.slotsState == .loading)
                        .opacity(taken ? 0.45 : 1)
                        .accessibilityValue(taken ? "Unavailable" : "Available")
                    }
                }
            }
        }
    }

    private var detailsForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: "Your details",
                           subtitle: "Shared only with \(model.business.name) for this appointment.")
            VStack(spacing: 0) {
                TextField("Name", text: $customerName)
                    .textContentType(.name)
                    .textInputAutocapitalization(.words)
                    .padding(14)
                Divider().padding(.leading, 14)
                TextField("Phone number", text: $customerPhone)
                    .textContentType(.telephoneNumber)
                    .keyboardType(.phonePad)
                    .padding(14)
            }
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))

            PrimaryButton(title: bookButtonTitle, isLoading: isBooking, isEnabled: model.selectedSlot != nil) {
                Task { await book() }
            }
            .padding(.top, 6)

            Text("Your name and phone number are deleted from our servers \(DataRetention.personalDataDays) days after your appointment.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var bookButtonTitle: String {
        guard let slot = model.selectedSlot else { return "Choose a time" }
        let time = slot.start.formatted(Date.FormatStyle(timeZone: model.calendar.timeZone).weekday(.abbreviated).hour().minute())
        return "Book \(time)"
    }

    private func book() async {
        isBooking = true
        defer { isBooking = false }
        do {
            confirmed = try await model.book(name: customerName, phone: customerPhone,
                                             using: environment.service, context: context)
        } catch {
            errorMessage = error.customerMessage
        }
    }
}

private struct BookingConfirmation: View {
    let booking: LocalBooking
    let onBookAnother: () -> Void
    @State private var showCalendar = false

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "calendar.badge.checkmark")
                .font(.system(size: 60))
                .foregroundStyle(.tint)
            Text("You're booked").font(.title2.weight(.bold))
            VStack(spacing: 4) {
                Text(booking.serviceName).font(.headline)
                Text(booking.startDate.formatted(date: .complete, time: .shortened))
                    .foregroundStyle(.secondary)
                Text("Reference #\(booking.reference)")
                    .font(.system(.subheadline, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)

            PrimaryButton(title: "Add to Calendar") { showCalendar = true }
            Button("Book another appointment", action: onBookAnother)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
        .sheet(isPresented: $showCalendar) {
            CalendarEventSheet(booking: booking).ignoresSafeArea()
        }
    }
}
