#if DEBUG
import Foundation

/// In-memory store for Debug builds without a Firebase config, and for previews.
/// Never compiled into Release builds.
actor DemoMerchantStore: MerchantStore {
    private var profile: BusinessProfile?
    private var productList: [Product] = []
    private var saleList: [Sale] = []
    private var expenseList: [Expense] = []
    private var customerList: [Customer] = []
    private var campaignList: [Campaign] = []

    init() {}

    init(sample: SampleData) {
        profile = sample.profile
        productList = sample.products
        saleList = sample.sales
        expenseList = sample.expenses
        customerList = sample.customers
        campaignList = sample.campaigns
    }

    private func pause() async { try? await Task.sleep(for: .milliseconds(150)) }

    func loadProfile() async throws -> BusinessProfile? { await pause(); return profile }

    func createBusiness(profile: BusinessProfile, products: [Product]) async throws {
        await pause()
        self.profile = profile
        productList = products
    }

    func saveProfile(_ profile: BusinessProfile) async throws { self.profile = profile }

    func products() async throws -> [Product] {
        await pause()
        return productList.sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
    }

    func saveProduct(_ product: Product) async throws { upsert(&productList, product) }
    func deleteProduct(id: String) async throws { productList.removeAll { $0.id == id } }

    func sales(from start: Date, to end: Date) async throws -> [Sale] {
        await pause()
        return saleList.filter { $0.date >= start && $0.date < end }.sorted { $0.date > $1.date }
    }

    func sales(forCustomer customerId: String) async throws -> [Sale] {
        saleList.filter { $0.customerId == customerId }.sorted { $0.date > $1.date }
    }

    func recordSale(_ sale: Sale, customerLastVisit: Date?) async throws {
        saleList.append(sale)
        guard let id = sale.customerId, let index = customerList.firstIndex(where: { $0.id == id }) else { return }
        customerList[index].visitCount += 1
        customerList[index].totalSpend += sale.total
        if let customerLastVisit { customerList[index].lastVisitAt = customerLastVisit }
    }

    func deleteSale(_ sale: Sale) async throws {
        saleList.removeAll { $0.id == sale.id }
        guard let id = sale.customerId, let index = customerList.firstIndex(where: { $0.id == id }) else { return }
        customerList[index].visitCount -= 1
        customerList[index].totalSpend -= sale.total
    }

    func expenses(from start: Date, to end: Date) async throws -> [Expense] {
        await pause()
        return expenseList.filter { $0.date >= start && $0.date < end }.sorted { $0.date > $1.date }
    }

    func saveExpense(_ expense: Expense) async throws { upsert(&expenseList, expense) }
    func deleteExpense(id: String) async throws { expenseList.removeAll { $0.id == id } }

    func customers() async throws -> [Customer] {
        await pause()
        return customerList.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func createCustomer(_ customer: Customer) async throws { upsert(&customerList, customer) }

    func updateCustomerDetails(_ customer: Customer) async throws {
        guard let index = customerList.firstIndex(where: { $0.id == customer.id }) else { return }
        customerList[index].name = customer.name
        customerList[index].phone = customer.phone
        customerList[index].note = customer.note
        customerList[index].birthday = customer.birthday
    }

    func deleteCustomer(id: String) async throws { customerList.removeAll { $0.id == id } }

    func campaigns() async throws -> [Campaign] {
        await pause()
        return campaignList.sorted { $0.updatedAt > $1.updatedAt }
    }

    func saveCampaign(_ campaign: Campaign) async throws { upsert(&campaignList, campaign) }

    func deleteCampaign(id: String) async throws { campaignList.removeAll { $0.id == id } }

    func saveSession(_ session: SessionInfo) async throws {}

    func deleteEverything() async throws {
        profile = nil
        productList = []
        saleList = []
        expenseList = []
        customerList = []
        campaignList = []
    }

    private func upsert<T: Identifiable>(_ list: inout [T], _ value: T) where T.ID == String {
        if let index = list.firstIndex(where: { $0.id == value.id }) {
            list[index] = value
        } else {
            list.append(value)
        }
    }
}
#endif
