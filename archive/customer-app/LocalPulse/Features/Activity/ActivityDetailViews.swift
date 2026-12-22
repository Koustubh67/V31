import SwiftUI
import SwiftData

struct OrderDetailView: View {
    @Bindable var order: LocalOrder
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var context
    @State private var isChecking = false
    @State private var errorMessage: String?

    var body: some View {
        let accent = Color(hex: order.accentColor)
        List {
            Section {
                VStack(spacing: 10) {
                    Image(systemName: order.status.symbol)
                        .font(.system(size: 44))
                        .foregroundStyle(order.status.tint)
                        .contentTransition(.symbolEffect(.replace))
                    Text(order.status.title).font(.title2.weight(.bold))
                    if let eta = order.etaMinutes, eta > 0, !order.status.isFinal {
                        Text("Ready in about \(eta) min").foregroundStyle(.secondary)
                    }
                    Text("#\(order.reference)")
                        .font(.system(.title3, design: .monospaced).weight(.semibold))
                        .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)

                if order.status != .cancelled {
                    ProgressSteps(current: order.status.progressIndex, accent: accent)
                }
            }

            Section("Order") {
                LabeledContent("From", value: order.businessName)
                LabeledContent("Items", value: order.itemsSummary)
                LabeledContent("Collect", value: order.tableNumber.map { "Table \($0)" } ?? "Pickup")
                LabeledContent("Total", value: order.total.currency(order.currency))
                LabeledContent("Placed", value: order.createdAt.formatted(date: .abbreviated, time: .shortened))
            }

            Section {
                Button {
                    Task { await checkStatus() }
                } label: {
                    HStack {
                        Label("Check for updates", systemImage: "arrow.clockwise")
                        Spacer()
                        if isChecking { ProgressView() }
                    }
                }
                .disabled(isChecking || order.status.isFinal)
            } footer: {
                if let checked = order.lastCheckedAt {
                    Text("Last checked \(checked.formatted(.relative(presentation: .named))).")
                }
            }
        }
        .navigationTitle("Order")
        .navigationBarTitleDisplayMode(.inline)
        .tint(accent)
        .errorAlert("Couldn't check status", message: $errorMessage)
    }

    private func checkStatus() async {
        isChecking = true
        defer { isChecking = false }
        do {
            let remote = try await environment.service.orderStatus(id: order.orderId)
            withAnimation {
                order.status = remote.status
                order.etaMinutes = remote.etaMinutes
                order.lastCheckedAt = .now
            }
            LoyaltyLedger.awardStampIfEarned(for: order, in: context)
            try? context.save()
        } catch {
            errorMessage = error.customerMessage
        }
    }
}

private struct ProgressSteps: View {
    let current: Int
    let accent: Color

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(OrderStatus.progressSteps.enumerated()), id: \.offset) { index, step in
                VStack(spacing: 6) {
                    Circle()
                        .fill(index <= current ? accent : Color(.systemFill))
                        .frame(width: 14, height: 14)
                    Text(shortTitle(step))
                        .font(.caption2)
                        .foregroundStyle(index <= current ? .primary : .secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(current + 1) of \(OrderStatus.progressSteps.count)")
    }

    private func shortTitle(_ status: OrderStatus) -> String {
        switch status {
        case .placed: "Placed"
        case .preparing: "Preparing"
        case .ready: "Ready"
        case .completed: "Collected"
        default: status.title
        }
    }
}

struct BookingDetailView: View {
    @Bindable var booking: LocalBooking
    @State private var showCalendar = false

    var body: some View {
        let accent = Color(hex: booking.accentColor)
        List {
            Section {
                VStack(spacing: 8) {
                    Text(booking.serviceName).font(.title2.weight(.bold))
                    Text(booking.businessName).foregroundStyle(.secondary)
                    StatusPill(text: booking.status.title, symbol: "calendar", tint: accent)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            Section("Appointment") {
                LabeledContent("When", value: booking.startDate.formatted(date: .complete, time: .shortened))
                LabeledContent("Duration", value: "\(booking.durationMinutes) min")
                if !booking.businessAddress.isEmpty {
                    LabeledContent("Where", value: booking.businessAddress)
                }
                LabeledContent("Reference", value: "#\(booking.reference)")
            }
            if booking.startDate > .now && booking.status != .cancelled {
                Section {
                    Button { showCalendar = true } label: {
                        Label("Add to Calendar", systemImage: "calendar.badge.plus")
                    }
                } footer: {
                    Text("To change or cancel, please contact \(booking.businessName) directly.")
                }
            }
        }
        .navigationTitle("Appointment")
        .navigationBarTitleDisplayMode(.inline)
        .tint(accent)
        .sheet(isPresented: $showCalendar) {
            CalendarEventSheet(booking: booking).ignoresSafeArea()
        }
    }
}
