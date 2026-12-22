import SwiftUI

struct MenuSection: View {
    let model: StorefrontViewModel
    @State private var dietaryFilter: Set<DietaryTag> = []
    @State private var selectedItem: MenuItem?

    private var currency: String { model.business?.currency ?? "INR" }

    private var availableTags: [DietaryTag] {
        let present = Set(model.menu.flatMap(\.dietaryTags))
        return DietaryTag.allCases.filter(present.contains)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if !availableTags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(availableTags) { tag in
                            FilterChip(title: tag.title, symbol: tag.symbol, isSelected: dietaryFilter.contains(tag)) {
                                if dietaryFilter.contains(tag) { dietaryFilter.remove(tag) } else { dietaryFilter.insert(tag) }
                            }
                        }
                    }
                }
            }

            let groups = filteredGroups
            if model.menu.isEmpty, model.state != .loaded {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
            } else if groups.isEmpty {
                ContentUnavailableView("Nothing matches", systemImage: "line.3.horizontal.decrease.circle",
                                       description: Text("Try removing a dietary filter."))
            } else {
                ForEach(groups, id: \.name) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(group.name).font(.title3.weight(.bold))
                        VStack(spacing: 0) {
                            ForEach(group.items) { item in
                                MenuItemRow(item: item, currency: currency) { selectedItem = item }
                                if item.id != group.items.last?.id { Divider().padding(.leading, 14) }
                            }
                        }
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                    }
                }
                Text("Stock is checked again when you place your order.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.bottom, 72)
        .sheet(item: $selectedItem) { item in
            MenuItemSheet(item: item, currency: currency) { options, quantity in
                model.cart.add(item, options: options, quantity: quantity)
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var filteredGroups: [(name: String, items: [MenuItem])] {
        model.menuCategories.compactMap { group in
            let items = group.items.filter { dietaryFilter.isSubset(of: Set($0.dietaryTags)) }
            return items.isEmpty ? nil : (group.name, items)
        }
    }
}

private struct MenuItemRow: View {
    let item: MenuItem
    let currency: String
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(item.name).font(.headline)
                        ForEach(item.dietaryTags) { tag in
                            Image(systemName: tag.symbol)
                                .font(.caption)
                                .foregroundStyle(.green)
                                .accessibilityLabel(tag.title)
                        }
                    }
                    if !item.details.isEmpty {
                        Text(item.details)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    HStack(spacing: 8) {
                        Text(item.price.currency(currency)).font(.subheadline.weight(.semibold))
                        if !item.inStock {
                            Text("Sold out")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.fill.secondary, in: Capsule())
                        }
                    }
                }
                Spacer(minLength: 8)
                if let url = item.imageURL {
                    AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color(.tertiarySystemFill) }
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(item.inStock ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
            }
            .padding(14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!item.inStock)
        .opacity(item.inStock ? 1 : 0.5)
        .accessibilityHint(item.inStock ? "Customise and add to cart" : "Sold out")
    }
}

struct MenuItemSheet: View {
    let item: MenuItem
    let currency: String
    let onAdd: ([SelectedOption], Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selections: [String: Set<String>]
    @State private var quantity = 1

    init(item: MenuItem, currency: String, onAdd: @escaping ([SelectedOption], Int) -> Void) {
        self.item = item
        self.currency = currency
        self.onAdd = onAdd
        // Pre-select the first option of required single-choice groups (e.g. "Regular").
        var initial: [String: Set<String>] = [:]
        for group in item.modifierGroups where group.isRequired && !group.allowsMultiple {
            if let first = group.options.first { initial[group.id] = [first.id] }
        }
        _selections = State(initialValue: initial)
    }

    private var selectedOptions: [SelectedOption] {
        item.modifierGroups.flatMap { group in
            group.options
                .filter { selections[group.id]?.contains($0.id) == true }
                .map { SelectedOption(groupName: group.name, optionId: $0.id, optionName: $0.name, priceDelta: $0.priceDelta) }
        }
    }

    private var missingRequired: Bool {
        item.modifierGroups.contains { $0.isRequired && (selections[$0.id]?.isEmpty ?? true) }
    }

    private var total: Double {
        (item.price + selectedOptions.reduce(0) { $0 + $1.priceDelta }) * Double(quantity)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.name).font(.title2.weight(.bold))
                        if !item.details.isEmpty {
                            Text(item.details).foregroundStyle(.secondary)
                        }
                        Text(item.price.currency(currency)).font(.headline)
                    }
                    .padding(.vertical, 4)
                }

                ForEach(item.modifierGroups) { group in
                    Section {
                        ForEach(group.options) { option in
                            Button { toggle(option, in: group) } label: {
                                HStack {
                                    Image(systemName: symbol(for: option, in: group))
                                        .foregroundStyle(.tint)
                                    Text(option.name).foregroundStyle(.primary)
                                    Spacer()
                                    if option.priceDelta != 0 {
                                        Text("+\(option.priceDelta.currency(currency))").foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    } header: {
                        HStack {
                            Text(group.name)
                            Spacer()
                            Text(group.isRequired ? "Required" : (group.allowsMultiple ? "Optional · choose any" : "Optional"))
                        }
                    }
                }

                Section {
                    Stepper("Quantity: \(quantity)", value: $quantity, in: 1...Cart.maxQuantity)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: "Add \(quantity) · \(total.currency(currency))", isEnabled: !missingRequired) {
                    onAdd(selectedOptions, quantity)
                    dismiss()
                }
                .padding()
                .background(.bar)
            }
        }
    }

    private func symbol(for option: ModifierOption, in group: ModifierGroup) -> String {
        let selected = selections[group.id]?.contains(option.id) == true
        if group.allowsMultiple { return selected ? "checkmark.square.fill" : "square" }
        return selected ? "largecircle.fill.circle" : "circle"
    }

    private func toggle(_ option: ModifierOption, in group: ModifierGroup) {
        var current = selections[group.id] ?? []
        if group.allowsMultiple {
            if current.contains(option.id) { current.remove(option.id) } else { current.insert(option.id) }
        } else if current.contains(option.id) {
            // Optional single-choice groups can be cleared; required ones always keep a choice.
            if !group.isRequired { current.removeAll() }
        } else {
            current = [option.id]
        }
        selections[group.id] = current
    }
}
