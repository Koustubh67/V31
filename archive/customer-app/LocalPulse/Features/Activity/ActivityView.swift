import SwiftUI
import SwiftData

/// Orders and appointments made from this iPhone. Statuses are fetched on open and on
/// pull-to-refresh — there are no live listeners.
struct ActivityView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var context
    @Query(sort: \LocalOrder.createdAt, order: .reverse) private var orders: [LocalOrder]
    @Query(sort: \LocalBooking.startDate) private var bookings: [LocalBooking]
    @State private var isRefreshing = false
    @State private var refreshFailed = false

    private var upcomingBookings: [LocalBooking] {
        bookings.filter { $0.endDate >= .now && $0.status != .cancelled }
    }

    private var pastBookings: [LocalBooking] {
        bookings.filter { $0.endDate < .now || $0.status == .cancelled }.reversed()
    }

    var body: some View {
        NavigationStack {
            Group {
                if orders.isEmpty && bookings.isEmpty {
                    ContentUnavailableView {
                        Label("No activity yet", systemImage: "clock.arrow.circlepath")
                    } description: {
                        Text("Orders and appointments you make will show up here.")
                    } actions: {
                        Button("Discover businesses") { router.selectedTab = .discover }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    list
                }
            }
            .navigationTitle("Activity")
            .task { await refresh() }
        }
    }

    private var list: some View {
        List {
            if refreshFailed {
                Label("Couldn't reach the server. Showing the last known status.", systemImage: "wifi.exclamationmark")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if !upcomingBookings.isEmpty {
                Section("Upcoming appointments") {
                    ForEach(upcomingBookings) { booking in
                        NavigationLink { BookingDetailView(booking: booking) } label: { BookingRow(booking: booking) }
                    }
                }
            }

            if !orders.isEmpty {
                Section("Orders") {
                    ForEach(orders) { order in
                        NavigationLink { OrderDetailView(order: order) } label: { OrderRow(order: order) }
                    }
                }
            }

            if !pastBookings.isEmpty {
                Section("Past appointments") {
                    ForEach(pastBookings) { booking in
                        NavigationLink { BookingDetailView(booking: booking) } label: { BookingRow(booking: booking) }
                    }
                }
            }
        }
        .refreshable { await refresh() }
    }

    private func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        // Only recent items are polled; older ones keep their last known status.
        let cutoff = Date.now.addingTimeInterval(-7 * 24 * 3600)
        let ok = await ActivitySync.refresh(
            orders: orders.filter { $0.createdAt > cutoff },
            bookings: bookings.filter { $0.startDate > cutoff },
            service: environment.service,
            context: context
        )
        refreshFailed = !ok
    }
}

private struct OrderRow: View {
    let order: LocalOrder

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: order.status.symbol)
                .font(.title3)
                .foregroundStyle(Color(hex: order.accentColor))
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 3) {
                Text(order.businessName).font(.headline)
                Text(order.itemsSummary).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Text(order.createdAt.formatted(.relative(presentation: .named)))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            StatusPill(text: order.status.title, symbol: "circle.fill", tint: order.status.tint)
                .labelStyle(.titleOnly)
        }
        .padding(.vertical, 2)
    }
}

private struct BookingRow: View {
    let booking: LocalBooking

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(booking.startDate.formatted(.dateTime.month(.abbreviated)))
                    .font(.caption2.weight(.semibold))
                    .textCase(.uppercase)
                Text(booking.startDate.formatted(.dateTime.day()))
                    .font(.title3.weight(.bold))
            }
            .foregroundStyle(Color(hex: booking.accentColor))
            .frame(width: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(booking.businessName).font(.headline)
                Text("\(booking.serviceName) · \(booking.startDate.formatted(date: .omitted, time: .shortened))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if booking.status != .booked {
                StatusPill(text: booking.status.title, symbol: "circle.fill",
                           tint: booking.status == .cancelled ? .red : .green)
                    .labelStyle(.titleOnly)
            }
        }
        .padding(.vertical, 2)
    }
}

extension OrderStatus {
    var tint: Color {
        switch self {
        case .ready: .green
        case .completed: .secondary
        case .cancelled: .red
        case .preparing, .accepted: .orange
        case .placed, .unknown: .blue
        }
    }
}
