import SwiftUI
import SwiftData

/// Plain-language privacy summary and a way to erase everything stored on this device.
struct PrivacyView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage(CustomerProfileKey.name) private var customerName = ""
    @AppStorage(CustomerProfileKey.phone) private var customerPhone = ""
    @State private var confirmErase = false
    @State private var erased = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("No account, no sign-in", systemImage: "person.crop.circle.badge.xmark")
                    Label("No tracking, analytics or ads", systemImage: "eye.slash")
                    Label("No location access", systemImage: "location.slash")
                } footer: {
                    Text("LocalPulse doesn't know who you are. There's nothing to sign up for and no profile on our servers.")
                }

                Section("Stays on this iPhone") {
                    Label("Favourites, order and booking history", systemImage: "iphone")
                    Label("Loyalty cards and vouchers", systemImage: "wallet.pass")
                    Label("Name and phone you typed at checkout", systemImage: "character.cursor.ibeam")
                }

                Section {
                    Label("Orders: your first name, items and any note", systemImage: "bag")
                    Label("Appointments: your name and phone number", systemImage: "calendar")
                } header: {
                    Text("Shared with a business, only when you order or book")
                } footer: {
                    Text("Sent only to the business you chose, never to other customers or third parties, and deleted automatically \(DataRetention.personalDataDays) days later. Nobody else can look it up.")
                }

                Section {
                    Button("Erase data on this iPhone", role: .destructive) { confirmErase = true }
                } footer: {
                    if erased {
                        Text("All LocalPulse data on this iPhone has been erased.")
                    } else {
                        Text("Removes favourites, history, loyalty cards, vouchers and saved checkout details from this device.")
                    }
                }
            }
            .navigationTitle("Privacy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .confirmationDialog("Erase all LocalPulse data on this iPhone?", isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Erase", role: .destructive, action: erase)
            } message: {
                Text("Loyalty stamps and unused vouchers will be lost. This can't be undone.")
            }
        }
    }

    private func erase() {
        try? LocalStore.eraseAll(in: context)
        customerName = ""
        customerPhone = ""
        erased = true
    }
}
