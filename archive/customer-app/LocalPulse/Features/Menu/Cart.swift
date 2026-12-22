import Foundation
import Observation

@Observable
@MainActor
final class Cart {
    static let maxLines = 30
    static let maxQuantity = 20

    private(set) var lines: [CartLine] = []

    var isEmpty: Bool { lines.isEmpty }
    var itemCount: Int { lines.reduce(0) { $0 + $1.quantity } }
    var total: Double { lines.reduce(0) { $0 + $1.lineTotal } }

    func add(_ item: MenuItem, options: [SelectedOption], quantity: Int) {
        guard item.inStock, quantity > 0 else { return }
        if let index = lines.firstIndex(where: { $0.matches(item: item, options: options) }) {
            lines[index].quantity = min(Self.maxQuantity, lines[index].quantity + quantity)
        } else if lines.count < Self.maxLines {
            lines.append(CartLine(item: item, options: options, quantity: min(Self.maxQuantity, quantity)))
        }
    }

    func setQuantity(_ quantity: Int, for lineId: UUID) {
        guard let index = lines.firstIndex(where: { $0.id == lineId }) else { return }
        if quantity <= 0 {
            lines.remove(at: index)
        } else {
            lines[index].quantity = min(Self.maxQuantity, quantity)
        }
    }

    func remove(lineIds: [UUID]) {
        lines.removeAll { lineIds.contains($0.id) }
    }

    func clear() {
        lines.removeAll()
    }

    /// Refreshes item details (price, name) from a newer copy of the menu.
    func reprice(using menu: [MenuItem]) {
        let byId = Dictionary(menu.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for index in lines.indices {
            guard let fresh = byId[lines[index].item.id] else { continue }
            lines[index].item = fresh
            // Keep only options that still exist, with their current prices.
            let freshOptions = Dictionary(
                fresh.modifierGroups.flatMap(\.options).map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            lines[index].options = lines[index].options.compactMap { selected in
                guard let option = freshOptions[selected.optionId] else { return nil }
                return SelectedOption(groupName: selected.groupName, optionId: option.id,
                                      optionName: option.name, priceDelta: option.priceDelta)
            }
        }
    }

    /// Removes lines whose item is missing or sold out. Returns their names.
    @discardableResult
    func removeUnavailable(using menu: [MenuItem]) -> [String] {
        let inStock = Set(menu.filter(\.inStock).map(\.id))
        let unavailable = lines.filter { !inStock.contains($0.item.id) }
        lines.removeAll { !inStock.contains($0.item.id) }
        var seen = Set<String>()
        return unavailable.map(\.item.name).filter { seen.insert($0).inserted }
    }
}
