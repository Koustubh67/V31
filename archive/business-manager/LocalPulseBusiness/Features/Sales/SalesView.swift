import SwiftUI

struct SalesView: View {
    @Environment(MerchantSession.self) private var session
    @State private var segment: Segment = .sales
    @State private var olderSales: [Sale] = []
    @State private var olderExpenses: [Expense] = []
    @State private var oldestLoaded: Date?
    @State private var isLoadingOlder = false
    @State private var sheet: Sheet?
    @State private var pendingDeleteSale: Sale?
    @State private var errorMessage: String?

    enum Segment: String, CaseIterable, Identifiable {
        case sales = "Sales", expenses = "Expenses"
        var id: String { rawValue }
    }

    enum Sheet: Identifiable {
        case recordSale
        case expense(Expense?)

        var id: String {
            switch self {
            case .recordSale: "sale"
            case .expense(let expense): "expense-\(expense?.id ?? "new")"
            }
        }
    }

    private var allSales: [Sale] { session.recentSales + olderSales }
    private var allExpenses: [Expense] { session.recentExpenses + olderExpenses }
    private var rangeStart: Date { oldestLoaded ?? session.recentStart }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    summary
                } header: {
                    Picker("Show", selection: $segment) {
                        ForEach(Segment.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .textCase(nil)
                    .padding(.bottom, 10)
                }

                switch segment {
                case .sales: salesSections
                case .expenses: expenseSections
                }

                Section {
                    Button {
                        Task { await loadOlder() }
                    } label: {
                        HStack {
                            Text("Show 30 more days")
                            Spacer()
                            if isLoadingOlder { ProgressView() }
                        }
                    }
                    .disabled(isLoadingOlder)
                } footer: {
                    Text("Showing since \(rangeStart.formatted(date: .abbreviated, time: .omitted)).")
                }
            }
            .navigationTitle(segment.rawValue)
            .navigationDestination(for: Sale.self) { SaleDetailView(sale: $0) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        sheet = segment == .sales ? .recordSale : .expense(nil)
                    } label: {
                        Label(segment == .sales ? "Record sale" : "Add expense", systemImage: "plus")
                    }
                }
            }
            .refreshable {
                olderSales = []
                olderExpenses = []
                oldestLoaded = nil
                await session.refresh()
            }
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .recordSale: RecordSaleSheet()
                case .expense(let expense): ExpenseSheet(expense: expense)
                }
            }
            .confirmationDialog("Delete this sale?", isPresented: Binding(
                get: { pendingDeleteSale != nil }, set: { if !$0 { pendingDeleteSale = nil } }
            ), titleVisibility: .visible, presenting: pendingDeleteSale) { sale in
                Button("Delete \(sale.total.money(session.currency))", role: .destructive) {
                    Task { await delete(sale) }
                }
            } message: { _ in
                Text("It's removed from your totals and from the customer's visit history.")
            }
            .errorAlert(message: $errorMessage)
        }
    }

    // MARK: Summary

    private var summary: some View {
        let isSales = segment == .sales
        let total = isSales ? allSales.reduce(0) { $0 + $1.total } : allExpenses.reduce(0) { $0 + $1.amount }
        let count = isSales ? allSales.count : allExpenses.count
        let days = max(1, Calendar.current.dateComponents([.day], from: rangeStart, to: .now).day ?? 1)
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(isSales ? "Revenue" : "Spent").font(.caption).foregroundStyle(.secondary)
                Text(total.money(session.currency)).font(.title3.weight(.bold)).monospacedDigit()
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(count) \(isSales ? "sales" : "expenses")").font(.subheadline.weight(.medium))
                Text("\((total / Double(days)).money(session.currency)) a day").font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Sales

    @ViewBuilder
    private var salesSections: some View {
        let byDay = Dictionary(grouping: allSales) { Calendar.current.startOfDay(for: $0.date) }
        if byDay.isEmpty {
            Section {
                ContentUnavailableView {
                    Label("No sales yet", systemImage: "indianrupeesign.circle")
                } description: {
                    Text("Record each sale in a couple of taps. Insights get better with every one.")
                } actions: {
                    Button("Record a sale") { sheet = .recordSale }.buttonStyle(.borderedProminent)
                }
            }
        }
        ForEach(byDay.keys.sorted(by: >), id: \.self) { day in
            let sales = byDay[day] ?? []
            Section {
                ForEach(sales.sorted { $0.date > $1.date }) { sale in
                    NavigationLink(value: sale) {
                        SaleRow(sale: sale, customerName: session.customer(id: sale.customerId)?.name, currency: session.currency)
                    }
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) { pendingDeleteSale = sale }
                    }
                }
            } header: {
                DayHeader(title: day.dayTitle, total: sales.reduce(0) { $0 + $1.total }.money(session.currency), count: sales.count)
            }
        }
    }

    // MARK: Expenses

    @ViewBuilder
    private var expenseSections: some View {
        let byDay = Dictionary(grouping: allExpenses) { Calendar.current.startOfDay(for: $0.date) }
        if byDay.isEmpty {
            Section {
                ContentUnavailableView {
                    Label("No expenses yet", systemImage: "arrow.down.circle")
                } description: {
                    Text("Add rent, stock, salaries and bills to see your real profit.")
                } actions: {
                    Button("Add an expense") { sheet = .expense(nil) }.buttonStyle(.borderedProminent)
                }
            }
        }
        ForEach(byDay.keys.sorted(by: >), id: \.self) { day in
            let expenses = byDay[day] ?? []
            Section {
                ForEach(expenses) { expense in
                    Button { sheet = .expense(expense) } label: {
                        ExpenseRow(expense: expense, currency: session.currency)
                    }
                    .foregroundStyle(.primary)
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            Task {
                                do { try await session.deleteExpense(expense); olderExpenses.removeAll { $0.id == expense.id } }
                                catch { errorMessage = error.userMessage }
                            }
                        }
                    }
                }
            } header: {
                DayHeader(title: day.dayTitle, total: expenses.reduce(0) { $0 + $1.amount }.money(session.currency), count: expenses.count)
            }
        }
    }

    // MARK: Actions

    private func loadOlder() async {
        isLoadingOlder = true
        defer { isLoadingOlder = false }
        let end = rangeStart
        let start = Calendar.current.date(byAdding: .day, value: -30, to: end) ?? end
        do {
            async let sales = session.store.sales(from: start, to: end)
            async let expenses = session.store.expenses(from: start, to: end)
            olderSales += try await sales
            olderExpenses += try await expenses
            oldestLoaded = start
        } catch {
            errorMessage = error.userMessage
        }
    }

    private func delete(_ sale: Sale) async {
        do {
            try await session.deleteSale(sale)
            olderSales.removeAll { $0.id == sale.id }
        } catch {
            errorMessage = error.userMessage
        }
    }
}

private struct DayHeader: View {
    let title: String
    let total: String
    let count: Int

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text("\(count) · \(total)").monospacedDigit()
        }
        .font(.footnote.weight(.semibold))
    }
}

struct SaleRow: View {
    let sale: Sale
    let customerName: String?
    let currency: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: sale.paymentMethod.symbol)
                .foregroundStyle(.secondary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(sale.summary.isEmpty ? "Sale" : sale.summary)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text(sale.date.formatted(date: .omitted, time: .shortened))
                    Text("·")
                    Text(sale.paymentMethod.title)
                    if let customerName {
                        Text("·")
                        Text(customerName).lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Text(sale.total.money(currency))
                .font(.body.weight(.semibold))
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ExpenseRow: View {
    let expense: Expense
    let currency: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: expense.category.symbol)
                .foregroundStyle(.secondary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(expense.note.isEmpty ? expense.category.title : expense.note).lineLimit(1)
                Text(expense.category.title).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(expense.amount.money(currency))
                .font(.body.weight(.semibold))
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Sale detail

struct SaleDetailView: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let sale: Sale
    @State private var confirmDelete = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                ForEach(Array(sale.items.enumerated()), id: \.offset) { _, item in
                    HStack {
                        Text(item.quantity > 1 ? "\(item.quantity) × \(item.name)" : item.name)
                        Spacer()
                        Text(item.lineTotal.money(session.currency)).monospacedDigit()
                    }
                }
                if sale.discount > 0 {
                    HStack {
                        Text("Discount")
                        Spacer()
                        Text("−\(sale.discount.money(session.currency))").monospacedDigit()
                    }
                    .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Total").fontWeight(.semibold)
                    Spacer()
                    Text(sale.total.money(session.currency)).fontWeight(.bold).monospacedDigit()
                }
            }

            Section {
                LabeledContent("When", value: sale.date.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Paid by") { Label(sale.paymentMethod.title, systemImage: sale.paymentMethod.symbol) }
                if let customer = session.customer(id: sale.customerId) {
                    NavigationLink { CustomerDetailView(customerId: customer.id) } label: {
                        LabeledContent("Customer", value: customer.name)
                    }
                } else if sale.customerId != nil {
                    LabeledContent("Customer", value: "Deleted customer")
                }
                if let campaign = session.campaign(id: sale.campaignId) {
                    LabeledContent("Came from", value: campaign.title)
                }
                if let note = sale.note, !note.isEmpty {
                    LabeledContent("Note", value: note)
                }
            }

            Section {
                Button("Delete sale", role: .destructive) { confirmDelete = true }
            }
        }
        .navigationTitle(sale.date.dayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete this sale?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task {
                    do {
                        try await session.deleteSale(sale)
                        dismiss()
                    } catch {
                        errorMessage = error.userMessage
                    }
                }
            }
        }
        .errorAlert(message: $errorMessage)
    }
}
