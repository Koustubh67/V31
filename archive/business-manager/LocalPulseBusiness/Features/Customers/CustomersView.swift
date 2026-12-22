import SwiftUI
import ContactsUI

struct CustomersView: View {
    @Environment(MerchantSession.self) private var session
    @State private var filter: Filter = .all
    @State private var search = ""
    @State private var showForm = false

    enum Filter: String, CaseIterable, Identifiable {
        case all = "All", regulars = "Regulars", lapsed = "Haven't returned", new = "New"
        var id: String { rawValue }
    }

    private func matches(_ customer: Customer, _ filter: Filter, now: Date = .now) -> Bool {
        switch filter {
        case .all: true
        case .regulars: customer.visitCount >= 3
        case .lapsed: customer.visitCount > 0 && (customer.daysSinceLastVisit(now: now) ?? 0) >= InsightsEngine.lapsedAfterDays
        case .new: (Calendar.current.dateComponents([.day], from: customer.createdAt, to: now).day ?? 0) < 30
        }
    }

    private var filtered: [Customer] {
        let query = search.trimmed
        return session.customers
            .filter { matches($0, filter) }
            .filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || (!query.dialable.isEmpty && $0.phone.dialable.contains(query.dialable)) }
            .sorted {
                switch filter {
                case .lapsed, .regulars: $0.totalSpend > $1.totalSpend
                default: ($0.lastVisitAt ?? $0.createdAt) > ($1.lastVisitAt ?? $1.createdAt)
                }
            }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Filter.allCases) { option in
                                let count = session.customers.filter { matches($0, option) }.count
                                FilterChip(title: "\(option.rawValue) \(count)", isSelected: filter == option,
                                           tint: option == .lapsed ? ChartPalette.warning : nil) { filter = option }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                if filter == .lapsed && !filtered.isEmpty {
                    Section {
                        Label("These customers used to visit but haven't been back in \(InsightsEngine.lapsedAfterDays)+ days. Open one and send a WhatsApp offer to win them back.",
                              systemImage: "lightbulb")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    if session.customers.isEmpty {
                        ContentUnavailableView {
                            Label("No customers yet", systemImage: "person.2")
                        } description: {
                            Text("Add customers, or pick one when you record a sale, to see who your regulars are.")
                        } actions: {
                            Button("Add a customer") { showForm = true }.buttonStyle(.borderedProminent)
                        }
                    } else if filtered.isEmpty {
                        Text("No customers here.").foregroundStyle(.secondary)
                    }
                    ForEach(filtered) { customer in
                        NavigationLink(value: customer.id) {
                            CustomerRow(customer: customer, currency: session.currency)
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Name or phone")
            .navigationTitle("Customers")
            .navigationDestination(for: String.self) { CustomerDetailView(customerId: $0) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showForm = true } label: { Label("Add customer", systemImage: "plus") }
                }
            }
            .refreshable { try? await session.refreshCustomers() }
            .sheet(isPresented: $showForm) { CustomerFormSheet(customer: nil) }
        }
    }
}

struct CustomerRow: View {
    let customer: Customer
    let currency: String

    var body: some View {
        HStack(spacing: 12) {
            Text(customer.name.initials)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 38, height: 38)
                .background(Color(.tertiarySystemFill), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(customer.name).lineLimit(1)
                Text(visitText).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text(customer.totalSpend.money(currency))
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var visitText: String {
        let visits = customer.visitCount == 1 ? "1 visit" : "\(customer.visitCount) visits"
        guard let last = customer.lastVisitAt else { return customer.visitCount == 0 ? "No visits yet" : visits }
        return "\(visits) · \(last.formatted(.relative(presentation: .named)))"
    }
}

// MARK: - Detail

struct CustomerDetailView: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let customerId: String
    @State private var history: [Sale] = []
    @State private var historyState: LoadState = .idle
    @State private var sheet: Sheet?
    @State private var confirmDelete = false
    @State private var errorMessage: String?

    enum Sheet: String, Identifiable {
        case edit, message, recordSale
        var id: String { rawValue }
    }

    var body: some View {
        if let customer = session.customer(id: customerId) {
            content(customer)
        } else {
            ContentUnavailableView("Customer not found", systemImage: "person.crop.circle.badge.questionmark")
        }
    }

    private func content(_ customer: Customer) -> some View {
        List {
            Section {
                VStack(spacing: 10) {
                    Text(customer.name.initials)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.tint)
                        .frame(width: 64, height: 64)
                        .background(TintShapeStyle().opacity(0.14), in: Circle())
                    Text(customer.name).font(.title2.weight(.bold)).multilineTextAlignment(.center)
                    if !customer.phone.isEmpty {
                        Text(customer.phone).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 10) {
                        ActionButton(title: "Call", symbol: "phone.fill", isEnabled: Links.call(customer.phone) != nil) {
                            if let url = Links.call(customer.phone) { openURL(url) }
                        }
                        ActionButton(title: "Message", symbol: "message.fill", isEnabled: Links.whatsApp(customer.phone) != nil) {
                            sheet = .message
                        }
                        ActionButton(title: "Sale", symbol: "plus.circle.fill", isEnabled: true) {
                            sheet = .recordSale
                        }
                    }
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }

            Section {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                    StatCell(title: "Visits", value: "\(customer.visitCount)")
                    StatCell(title: "Total spent", value: customer.totalSpend.money(session.currency))
                    StatCell(title: "Average bill", value: customer.visitCount > 0 ? (customer.totalSpend / Double(customer.visitCount)).money(session.currency) : "–")
                    StatCell(title: "Last visit", value: customer.lastVisitAt?.formatted(.relative(presentation: .named)) ?? "–")
                }
                .padding(.vertical, 6)
            }

            if let days = customer.daysSinceLastVisit(), days >= InsightsEngine.lapsedAfterDays, customer.visitCount > 0 {
                Section {
                    Button { sheet = .message } label: {
                        Label("Hasn't visited in \(days) days. Send a win-back offer", systemImage: "arrow.uturn.backward.circle")
                    }
                    .disabled(Links.whatsApp(customer.phone) == nil)
                }
            }

            Section("About") {
                if let birthday = customer.birthday {
                    LabeledContent("Birthday", value: birthday.formatted(.dateTime.day().month(.wide)))
                }
                LabeledContent("Customer since", value: customer.createdAt.formatted(date: .abbreviated, time: .omitted))
                if !customer.note.isEmpty {
                    Text(customer.note).foregroundStyle(.secondary)
                }
            }

            Section("Visits") {
                switch historyState {
                case .idle, .loading:
                    ProgressView().frame(maxWidth: .infinity)
                case .failed(let message):
                    Text(message).foregroundStyle(.secondary)
                case .loaded:
                    if history.isEmpty {
                        Text("No sales recorded for this customer yet.").foregroundStyle(.secondary)
                    }
                    ForEach(history) { sale in
                        NavigationLink {
                            SaleDetailView(sale: sale)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(sale.summary).lineLimit(1)
                                    Text(sale.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(sale.total.money(session.currency)).monospacedDigit()
                            }
                        }
                    }
                }
            }

            Section {
                Button("Delete customer", role: .destructive) { confirmDelete = true }
            } footer: {
                Text("Their past sales stay in your totals.")
            }
        }
        .navigationTitle(customer.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Edit") { sheet = .edit }
        }
        .task(id: session.ledgerVersion) { await loadHistory() }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .edit: CustomerFormSheet(customer: customer)
            case .message: MessageCustomerSheet(customer: customer)
            case .recordSale: RecordSaleSheet(customerId: customer.id)
            }
        }
        .confirmationDialog("Delete \(customer.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task {
                    do { try await session.deleteCustomer(customer); dismiss() } catch { errorMessage = error.userMessage }
                }
            }
        }
        .errorAlert(message: $errorMessage)
    }

    private func loadHistory() async {
        if historyState != .loaded { historyState = .loading }
        do {
            history = try await session.store.sales(forCustomer: customerId)
            historyState = .loaded
        } catch {
            historyState = .failed(error.userMessage)
        }
    }
}

private struct ActionButton: View {
    let title: String
    let symbol: String
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.title3)
                Text(title).font(.caption.weight(.medium))
            }
            .frame(width: 84, height: 58)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .foregroundStyle(isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
        .disabled(!isEnabled)
    }
}

private struct StatCell: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - WhatsApp message

struct MessageCustomerSheet: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let customer: Customer
    @State private var kind: Kind
    @State private var message = ""

    enum Kind: String, CaseIterable, Identifiable {
        case winBack = "We miss you", thanks = "Thank you", offer = "Current offer", birthday = "Birthday"
        var id: String { rawValue }
    }

    init(customer: Customer) {
        self.customer = customer
        let lapsed = (customer.daysSinceLastVisit() ?? 0) >= InsightsEngine.lapsedAfterDays
        _kind = State(initialValue: lapsed ? .winBack : .thanks)
    }

    private var firstName: String { customer.name.split(separator: " ").first.map(String.init) ?? customer.name }

    private func template(_ kind: Kind) -> String {
        let business = session.profile.name
        switch kind {
        case .winBack:
            return "Hi \(firstName)! We've missed you at \(business). Come back this week and get 10% off your bill. Just show this message. See you soon!"
        case .thanks:
            return "Hi \(firstName), thank you for being a regular at \(business)! It means a lot to us. See you again soon."
        case .offer:
            if let offer = session.liveCampaigns().first(where: { !$0.offerText.isEmpty }) {
                let until = offer.endDate.formatted(.dateTime.day().month(.wide))
                return "Hi \(firstName)! \(offer.headline) at \(business): \(offer.offerText). \(offer.details) Valid till \(until)."
            }
            return "Hi \(firstName)! We have something new at \(business) and we'd love you to try it. Drop by this week!"
        case .birthday:
            return "Happy birthday, \(firstName)! 🎂 Celebrate with us at \(business): a treat is on us this week."
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Message", selection: $kind) {
                        ForEach(Kind.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.menu)
                    TextField("Message", text: $message, axis: .vertical)
                        .lineLimit(4...10)
                } footer: {
                    Text("Opens WhatsApp with this message for \(customer.name). Nothing is sent until you tap send there.")
                }
            }
            .navigationTitle("Message \(firstName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("WhatsApp") {
                        if let url = Links.whatsApp(customer.phone, message: message) {
                            openURL(url)
                            dismiss()
                        }
                    }
                    .disabled(Links.whatsApp(customer.phone) == nil || message.trimmed.isEmpty)
                }
            }
            .onAppear { message = template(kind) }
            .onChange(of: kind) { _, newValue in message = template(newValue) }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Form

struct CustomerFormSheet: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let existing: Customer?
    @State private var name: String
    @State private var phone: String
    @State private var hasBirthday: Bool
    @State private var birthday: Date
    @State private var note: String
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(customer: Customer?) {
        existing = customer
        _name = State(initialValue: customer?.name ?? "")
        _phone = State(initialValue: customer?.phone ?? "")
        _hasBirthday = State(initialValue: customer?.birthday != nil)
        _birthday = State(initialValue: customer?.birthday ?? Calendar.current.date(byAdding: .year, value: -25, to: .now) ?? .now)
        _note = State(initialValue: customer?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name).textContentType(.name)
                    TextField("Phone", text: $phone).keyboardType(.phonePad).textContentType(.telephoneNumber)
                    if existing == nil {
                        Button {
                            ContactPicker.shared.present { contactName, contactPhone in
                                if !contactName.isEmpty { name = contactName }
                                if let contactPhone { phone = contactPhone }
                            }
                        } label: {
                            Label("Fill from Contacts", systemImage: "person.crop.circle")
                        }
                    }
                } footer: {
                    if existing == nil {
                        Text("Contacts opens in a private picker. The app only gets the one contact you choose.")
                    }
                }
                Section {
                    Toggle("Birthday", isOn: $hasBirthday.animation())
                    if hasBirthday {
                        DatePicker("Date", selection: $birthday, in: ...Date.now, displayedComponents: .date)
                    }
                    TextField("Note, e.g. favourite order", text: $note, axis: .vertical)
                }
            }
            .navigationTitle(existing == nil ? "New customer" : "Edit customer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(name.trimmed.isEmpty || isSaving)
                }
            }
            .errorAlert(message: $errorMessage)
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            if var customer = existing {
                customer.name = name
                customer.phone = phone
                customer.birthday = hasBirthday ? birthday : nil
                customer.note = note.trimmed
                try await session.updateCustomer(customer)
            } else {
                try await session.createCustomer(Customer(name: name, phone: phone, note: note.trimmed,
                                                          birthday: hasBirthday ? birthday : nil))
            }
            dismiss()
        } catch {
            errorMessage = error.userMessage
        }
    }
}

// MARK: - Contacts

/// Presents the system contact picker. It runs out of process, so the app needs no Contacts
/// permission and only ever receives the single contact the merchant taps.
final class ContactPicker: NSObject, CNContactPickerDelegate {
    @MainActor static let shared = ContactPicker()
    private var completion: ((String, String?) -> Void)?

    @MainActor
    func present(_ completion: @escaping (String, String?) -> Void) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        guard let top else { return }
        let picker = CNContactPickerViewController()
        picker.delegate = self
        picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        self.completion = completion
        top.present(picker, animated: true)
    }

    func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
        let name = CNContactFormatter.string(from: contact, style: .fullName) ?? ""
        let phone = contact.phoneNumbers.first?.value.stringValue
        let completion = completion
        self.completion = nil
        DispatchQueue.main.async { completion?(name, phone) }
    }

    func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
        completion = nil
    }
}
