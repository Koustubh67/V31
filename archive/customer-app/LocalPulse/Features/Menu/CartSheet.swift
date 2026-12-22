import SwiftUI
import SwiftData

struct CartSheet: View {
    let model: StorefrontViewModel

    @Environment(AppEnvironment.self) private var environment
    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(CustomerProfileKey.name) private var customerName = ""
    @State private var fulfilment: Fulfilment = .pickup
    @State private var tableNumber = ""
    @State private var note = ""
    @State private var isPlacing = false
    @State private var errorMessage: String?
    @State private var placedOrder: LocalOrder?

    private var business: Business? { model.business }
    private var currency: String { business?.currency ?? "INR" }

    var body: some View {
        NavigationStack {
            Group {
                if let placedOrder {
                    OrderPlacedView(order: placedOrder) {
                        dismiss()
                        router.selectedTab = .activity
                    }
                } else {
                    checkoutForm
                }
            }
            .navigationTitle(placedOrder == nil ? "Your order" : "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(placedOrder == nil ? "Close" : "Done") { dismiss() }
                }
            }
            .errorAlert("Couldn't place order", message: $errorMessage)
        }
        .interactiveDismissDisabled(isPlacing)
    }

    private var checkoutForm: some View {
        Form {
            Section {
                ForEach(model.cart.lines) { line in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line.item.name).font(.headline)
                            if !line.optionsSummary.isEmpty {
                                Text(line.optionsSummary).font(.caption).foregroundStyle(.secondary)
                            }
                            Text(line.lineTotal.currency(currency)).font(.subheadline).monospacedDigit()
                        }
                        Spacer()
                        Stepper(
                            "\(line.quantity)",
                            value: Binding(
                                get: { line.quantity },
                                set: { model.cart.setQuantity($0, for: line.id) }
                            ),
                            in: 0...Cart.maxQuantity
                        )
                        .fixedSize()
                    }
                }
                .onDelete { offsets in
                    model.cart.remove(lineIds: offsets.map { model.cart.lines[$0].id })
                }
            }

            Section("Your details") {
                TextField("First name", text: $customerName)
                    .textContentType(.givenName)
                    .textInputAutocapitalization(.words)
                Picker("Collect", selection: $fulfilment) {
                    ForEach(Fulfilment.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if fulfilment == .table {
                    TextField("Table number", text: $tableNumber)
                        .keyboardType(.numbersAndPunctuation)
                }
                TextField("Note for the kitchen (optional)", text: $note, axis: .vertical)
                    .lineLimit(1...3)
            }

            Section {
                HStack {
                    Text("Total").font(.headline)
                    Spacer()
                    Text(model.cart.total.currency(currency)).font(.headline).monospacedDigit()
                }
            } footer: {
                Text("Pay at the counter. Only your first name and this order are shared with \(business?.name ?? "the business"), and they're deleted from our servers after \(DataRetention.personalDataDays) days.")
            }
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Place order", isLoading: isPlacing, isEnabled: !model.cart.isEmpty) {
                Task { await placeOrder() }
            }
            .padding()
            .background(.bar)
        }
    }

    private func placeOrder() async {
        isPlacing = true
        defer { isPlacing = false }
        do {
            placedOrder = try await model.placeOrder(
                customerName: customerName,
                fulfilment: fulfilment,
                tableNumber: tableNumber,
                note: note,
                using: environment.service,
                context: context
            )
        } catch {
            errorMessage = error.customerMessage
        }
    }
}

private struct OrderPlacedView: View {
    let order: LocalOrder
    let onTrack: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 72))
                .foregroundStyle(.tint)
                .symbolEffect(.bounce, value: order.orderId)
            Text("Order placed").font(.title.weight(.bold))
            Text("\(order.businessName) has your order.")
                .foregroundStyle(.secondary)
            VStack(spacing: 4) {
                Text("Reference").font(.caption).foregroundStyle(.secondary)
                Text("#\(order.reference)")
                    .font(.system(.title, design: .monospaced).weight(.bold))
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
            Text("Show this reference at the counter. Pull to refresh in Activity to see when it's ready.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
            PrimaryButton(title: "Track order", action: onTrack)
        }
        .padding()
    }
}
