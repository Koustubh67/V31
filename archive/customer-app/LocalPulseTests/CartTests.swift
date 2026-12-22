import XCTest
@testable import LocalPulse

@MainActor
final class CartTests: XCTestCase {
    private let large = ModifierOption(id: "large", name: "Large", priceDelta: 40)
    private let oat = ModifierOption(id: "oat", name: "Oat milk", priceDelta: 50)

    private func item(_ id: String, price: Double, inStock: Bool = true) -> MenuItem {
        MenuItem(id: id, name: id.capitalized, details: "", price: price, category: "Coffee",
                 inStock: inStock, dietary: [], imageUrl: nil, sortOrder: 0, modifierGroups: [
                    ModifierGroup(id: "size", name: "Size", isRequired: true, allowsMultiple: false, options: [large]),
                    ModifierGroup(id: "milk", name: "Milk", isRequired: false, allowsMultiple: false, options: [oat]),
                 ])
    }

    private func selected(_ option: ModifierOption, group: String) -> SelectedOption {
        SelectedOption(groupName: group, optionId: option.id, optionName: option.name, priceDelta: option.priceDelta)
    }

    func testTotalsIncludeModifiersAndQuantity() {
        let cart = Cart()
        cart.add(item("latte", price: 220), options: [selected(large, group: "Size"), selected(oat, group: "Milk")], quantity: 2)
        cart.add(item("chai", price: 120), options: [], quantity: 1)

        XCTAssertEqual(cart.itemCount, 3)
        XCTAssertEqual(cart.total, (220 + 40 + 50) * 2 + 120)
    }

    func testSameItemAndOptionsMergeIntoOneLine() {
        let cart = Cart()
        let latte = item("latte", price: 220)
        cart.add(latte, options: [selected(large, group: "Size")], quantity: 1)
        cart.add(latte, options: [selected(large, group: "Size")], quantity: 2)
        cart.add(latte, options: [], quantity: 1)

        XCTAssertEqual(cart.lines.count, 2)
        XCTAssertEqual(cart.lines.first?.quantity, 3)
    }

    func testSoldOutItemsCannotBeAdded() {
        let cart = Cart()
        cart.add(item("croissant", price: 150, inStock: false), options: [], quantity: 1)
        XCTAssertTrue(cart.isEmpty)
    }

    func testQuantityIsCappedAndZeroRemovesLine() {
        let cart = Cart()
        cart.add(item("latte", price: 220), options: [], quantity: 50)
        XCTAssertEqual(cart.lines.first?.quantity, Cart.maxQuantity)

        let lineId = cart.lines[0].id
        cart.setQuantity(0, for: lineId)
        XCTAssertTrue(cart.isEmpty)
    }

    func testRemoveUnavailableDropsItemsThatSoldOutSinceLoading() {
        let cart = Cart()
        cart.add(item("latte", price: 220), options: [], quantity: 1)
        cart.add(item("croissant", price: 150), options: [], quantity: 2)

        let freshMenu = [item("latte", price: 220), item("croissant", price: 150, inStock: false)]
        let removed = cart.removeUnavailable(using: freshMenu)

        XCTAssertEqual(removed, ["Croissant"])
        XCTAssertEqual(cart.lines.map(\.item.id), ["latte"])
    }

    func testRepriceUsesLatestMenuPrices() {
        let cart = Cart()
        cart.add(item("latte", price: 220), options: [selected(large, group: "Size")], quantity: 1)

        var fresh = item("latte", price: 250)
        fresh.modifierGroups[0].options[0].priceDelta = 60
        cart.reprice(using: [fresh])

        XCTAssertEqual(cart.total, 310)
    }
}
