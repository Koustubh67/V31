import SwiftUI

struct RecordSaleSheet: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var quantities: [String: Int] = [:]
    @State private var customLines: [SaleItem] = []
    @State private var discount: Double?
    @State private var payment: PaymentMethod = .upi
    @State private var customerId: String?
    @State private var campaignId: String?
    @State private var date = Date.now
    @State private var note = ""
    @State private var category: String?
    @State private var showCustomAmount = false
    @State private var showCustomerPicker = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(customerId: String? = nil) {
        _customerId = State(initialValue: customerId)
    }

    private var products: [Product] { session.activeProducts }
    private var categories: [String] {
        var seen = Set<String>()
        return products.map(\.category).filter { !$0.isEmpty && seen.insert($0).inserted }
    }
    private var visibleProducts: [Product] {
        guard let category else { return products }
        return products.filter { $0.category == category }
    }

    private var lines: [SaleItem] {
        products.compactMap { product in
            quantities[product.id].map {
                SaleItem(productId: product.id, name: product.name, quantity: $0, unitPrice: product.price, unitCost: product.cost)
            }
        } + customLines
    }

    private var subtotal: Double { lines.reduce(0) { $0 + $1.lineTotal } }
    private var total: Double { max(0, subtotal - (discount ?? 0)) }

    /// Campaigns a customer could plausibly have seen: live now or ended in the last week.
    private var attributableCampaigns: [Campaign] {
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now
        return session.campaigns.filter { $0.startDate <= .now && $0.endDate >= weekAgo }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if categories.count > 1 { categoryChips }
                    productGrid
                    if !lines.isEmpty { cart }
                    details
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Record sale")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if !lines.isEmpty {
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Clear") {
                            quantities = [:]
                            customLines = []
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: lines.isEmpty ? "Add items to record a sale" : "Save sale · \(total.money(session.currency))",
                              isLoading: isSaving, isEnabled: !lines.isEmpty) {
                    Task { await save() }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.bar)
            }
            .sheet(isPresented: $showCustomAmount) {
                CustomAmountSheet(currency: session.currency) { customLines.append($0) }
                    .presentationDetents([.medium])
            }
            .sheet(isPresented: $showCustomerPicker) {
                CustomerPickerSheet(selection: $customerId)
            }
            .errorAlert("Couldn't save the sale", message: $errorMessage)
            .interactiveDismissDisabled(!lines.isEmpty)
        }
    }

    // MARK: Products

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(title: "All", isSelected: category == nil) { category = nil }
                ForEach(categories, id: \.self) { name in
                    FilterChip(title: name, isSelected: category == name) { category = name }
                }
            }
        }
        .scrollClipDisabled()
    }

    private var productGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 10)], spacing: 10) {
            ForEach(visibleProducts) { product in
                ProductTile(product: product, quantity: quantities[product.id] ?? 0, currency: session.currency) {
                    quantities[product.id, default: 0] += 1
                } onRemove: {
                    decrement(product.id)
                }
            }
            Button { showCustomAmount = true } label: {
                VStack(spacing: 6) {
                    Image(systemName: "plus").font(.title3.weight(.semibold))
                    Text("Custom amount").font(.caption.weight(.medium)).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, minHeight: 84)
                .foregroundStyle(.tint)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(TintShapeStyle().opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func decrement(_ id: String) {
        guard let quantity = quantities[id] else { return }
        quantities[id] = quantity > 1 ? quantity - 1 : nil
    }

    // MARK: Cart

    private var cart: some View {
        VStack(spacing: 0) {
            ForEach(products.filter { quantities[$0.id] != nil }) { product in
                let quantity = quantities[product.id] ?? 0
                CartRow(name: product.name, quantity: quantity,
                        lineTotal: (product.price * Double(quantity)).money(session.currency),
                        onMinus: { decrement(product.id) },
                        onPlus: { quantities[product.id, default: 0] += 1 })
                Divider()
            }
            ForEach(Array(customLines.enumerated()), id: \.offset) { index, line in
                CartRow(name: line.name, quantity: line.quantity, lineTotal: line.lineTotal.money(session.currency),
                        onMinus: {
                            if customLines[index].quantity > 1 { customLines[index].quantity -= 1 } else { customLines.remove(at: index) }
                        },
                        onPlus: { customLines[index].quantity += 1 })
                Divider()
            }
            HStack {
                Text("Subtotal").foregroundStyle(.secondary)
                Spacer()
                Text(subtotal.money(session.currency)).monospacedDigit()
            }
            .padding(.vertical, 10)
        }
        .padding(.horizontal, 14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Details

    private var details: some View {
        VStack(spacing: 0) {
            DetailRow(title: "Discount") {
                DecimalField("0", value: $discount)
                    .frame(maxWidth: 120)
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("Paid by").font(.subheadline)
                HStack(spacing: 8) {
                    ForEach(PaymentMethod.allCases) { method in
                        PaymentOption(method: method, isSelected: payment == method) { payment = method }
                    }
                }
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            Divider()
            DetailRow(title: "Customer") {
                Button {
                    showCustomerPicker = true
                } label: {
                    HStack(spacing: 4) {
                        Text(session.customer(id: customerId)?.name ?? "Walk-in")
                            .foregroundStyle(customerId == nil ? .secondary : .primary)
                        Image(systemName: "chevron.up.chevron.down").font(.caption2).foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
            }
            if !attributableCampaigns.isEmpty {
                Divider()
                DetailRow(title: "Came from") {
                    Picker("Came from", selection: $campaignId) {
                        Text("Not sure").tag(String?.none)
                        ForEach(attributableCampaigns) { campaign in
                            Text(campaign.title).tag(Optional(campaign.id))
                        }
                    }
                    .labelsHidden()
                }
            }
            Divider()
            DetailRow(title: "When") {
                DatePicker("When", selection: $date, in: ...Date.now.addingTimeInterval(60))
                    .labelsHidden()
            }
            Divider()
            TextField("Note (optional)", text: $note)
                .padding(.vertical, 12)
        }
        .padding(.horizontal, 14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        let sale = Sale(date: date, items: lines, discount: min(discount ?? 0, subtotal), paymentMethod: payment,
                        customerId: customerId, campaignId: campaignId, note: note.trimmed.isEmpty ? nil : note.trimmed)
        do {
            try await session.recordSale(sale)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        } catch {
            errorMessage = error.userMessage
        }
    }
}

private struct ProductTile: View {
    let product: Product
    let quantity: Int
    let currency: String
    let onAdd: () -> Void
    let onRemove: () -> Void

    var body: some View {
        Button(action: onAdd) {
            VStack(alignment: .leading, spacing: 4) {
                Text(product.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text(product.price.money(currency))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(quantity > 0 ? AnyShapeStyle(TintShapeStyle().opacity(0.14)) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(quantity > 0 ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(Color.clear), lineWidth: 1.5)
            )
            .overlay(alignment: .topTrailing) {
                if quantity > 0 {
                    Text("\(quantity)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(minWidth: 22, minHeight: 22)
                        .background(TintShapeStyle(), in: Capsule())
                        .offset(x: 6, y: -6)
                }
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            if quantity > 0 {
                Button("Remove one", systemImage: "minus") { onRemove() }
            }
        }
        .accessibilityLabel("\(product.name), \(product.price.money(currency))")
        .accessibilityValue(quantity > 0 ? "\(quantity) added" : "")
        .accessibilityHint("Adds one")
        .accessibilityAction(named: "Remove one") { onRemove() }
    }
}

/// Equal-width payment buttons (icon over label) that fit four across on any iPhone.
private struct PaymentOption: View {
    let method: PaymentMethod
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: method.symbol).font(.body)
                Text(method.title).font(.caption.weight(.semibold)).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(isSelected ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(.fill.tertiary),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(method.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct CartRow: View {
    let name: String
    let quantity: Int
    let lineTotal: String
    let onMinus: () -> Void
    let onPlus: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(name).lineLimit(1)
            Spacer()
            HStack(spacing: 0) {
                Button(action: onMinus) { Image(systemName: "minus").frame(width: 30, height: 30) }
                    .accessibilityLabel("Remove one \(name)")
                Text("\(quantity)").monospacedDigit().frame(minWidth: 22)
                Button(action: onPlus) { Image(systemName: "plus").frame(width: 30, height: 30) }
                    .accessibilityLabel("Add one \(name)")
            }
            .buttonStyle(.borderless)
            .font(.subheadline.weight(.semibold))
            .background(Color(.tertiarySystemFill), in: Capsule())
            Text(lineTotal)
                .monospacedDigit()
                .frame(minWidth: 70, alignment: .trailing)
        }
        .padding(.vertical, 8)
    }
}

private struct DetailRow<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            content()
        }
        .frame(minHeight: 46)
    }
}

// MARK: - Custom amount

private struct CustomAmountSheet: View {
    @Environment(\.dismiss) private var dismiss
    let currency: String
    let onAdd: (SaleItem) -> Void
    @State private var name = ""
    @State private var amount: Double?
    @State private var quantity = 1

    var body: some View {
        NavigationStack {
            Form {
                TextField("What was it? (optional)", text: $name)
                HStack {
                    Text("Amount (\(Locale.current.currencySymbol(for: currency)))")
                    Spacer()
                    DecimalField("0", value: $amount)
                }
                Stepper("Quantity: \(quantity)", value: $quantity, in: 1...99)
            }
            .navigationTitle("Custom amount")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        onAdd(SaleItem(productId: nil, name: name.trimmed.isEmpty ? "Custom item" : name.trimmed,
                                       quantity: quantity, unitPrice: amount ?? 0, unitCost: nil))
                        dismiss()
                    }
                    .disabled((amount ?? 0) <= 0)
                }
            }
        }
    }
}

// MARK: - Customer picker

struct CustomerPickerSheet: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: String?
    @State private var search = ""
    @State private var newName = ""
    @State private var newPhone = ""
    @State private var isAdding = false
    @State private var errorMessage: String?

    private var results: [Customer] {
        let query = search.trimmed
        let digits = query.dialable
        let list = query.isEmpty ? session.customers : session.customers.filter {
            $0.name.localizedCaseInsensitiveContains(query) || (!digits.isEmpty && $0.phone.dialable.contains(digits))
        }
        return list.sorted { ($0.lastVisitAt ?? .distantPast) > ($1.lastVisitAt ?? .distantPast) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("New customer") {
                    TextField("Name", text: $newName).textContentType(.name)
                    TextField("Phone (optional)", text: $newPhone).keyboardType(.phonePad)
                    Button {
                        Task { await add() }
                    } label: {
                        HStack {
                            Label("Add and select", systemImage: "person.crop.circle.badge.plus")
                            if isAdding { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(newName.trimmed.isEmpty || isAdding)
                }
                Section(session.customers.isEmpty ? "" : "Recent") {
                    if selection != nil {
                        Button("Walk-in (no customer)") { selection = nil; dismiss() }
                    }
                    ForEach(results) { customer in
                        Button {
                            selection = customer.id
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(customer.name).foregroundStyle(.primary)
                                    Text(customer.phone.isEmpty ? "\(customer.visitCount) visits" : "\(customer.phone) · \(customer.visitCount) visits")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if selection == customer.id { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                    }
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name or phone")
            .navigationTitle("Customer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .errorAlert(message: $errorMessage)
        }
    }

    private func add() async {
        isAdding = true
        defer { isAdding = false }
        let customer = Customer(name: newName.trimmed, phone: newPhone.trimmed)
        do {
            try await session.createCustomer(customer)
            selection = customer.id
            dismiss()
        } catch {
            errorMessage = error.userMessage
        }
    }
}

// MARK: - Expense

struct ExpenseSheet: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let existing: Expense?
    @State private var amount: Double?
    @State private var category: ExpenseCategory
    @State private var date: Date
    @State private var note: String
    @State private var isSaving = false
    @State private var confirmDelete = false
    @State private var errorMessage: String?

    init(expense: Expense?) {
        existing = expense
        _amount = State(initialValue: expense?.amount)
        _category = State(initialValue: expense?.category ?? .stock)
        _date = State(initialValue: expense?.date ?? .now)
        _note = State(initialValue: expense?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text(Locale.current.currencySymbol(for: session.currency))
                            .font(.title.weight(.semibold))
                            .foregroundStyle(.secondary)
                        DecimalField("0", value: $amount)
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                    }
                }
                Section("Category") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], alignment: .leading, spacing: 8) {
                        ForEach(ExpenseCategory.allCases) { option in
                            FilterChip(title: option.title, symbol: option.symbol, isSelected: category == option) { category = option }
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    DatePicker("Date", selection: $date, in: ...Date.now.addingTimeInterval(60), displayedComponents: .date)
                    TextField("Note, e.g. \"Milk and coffee beans\"", text: $note)
                }
                if existing != nil {
                    Section {
                        Button("Delete expense", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(existing == nil ? "Add expense" : "Edit expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled((amount ?? 0) <= 0 || isSaving)
                }
            }
            .confirmationDialog("Delete this expense?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    Task {
                        guard let existing else { return }
                        do { try await session.deleteExpense(existing); dismiss() } catch { errorMessage = error.userMessage }
                    }
                }
            }
            .errorAlert(message: $errorMessage)
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        let expense = Expense(id: existing?.id ?? UUID().uuidString, date: date, amount: amount ?? 0, category: category, note: note)
        do {
            try await session.saveExpense(expense)
            dismiss()
        } catch {
            errorMessage = error.userMessage
        }
    }
}
