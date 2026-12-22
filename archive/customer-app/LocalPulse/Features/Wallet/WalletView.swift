import SwiftUI
import SwiftData

/// Loyalty cards and claimed vouchers, stored on this iPhone.
struct WalletView: View {
    @Environment(Router.self) private var router
    @Query(sort: \LoyaltyCard.updatedAt, order: .reverse) private var cards: [LoyaltyCard]
    @Query(sort: \ClaimedVoucher.claimedAt, order: .reverse) private var vouchers: [ClaimedVoucher]
    @State private var presentedVoucher: ClaimedVoucher?

    private var activeVouchers: [ClaimedVoucher] { vouchers.filter { $0.isActive() } }
    private var pastVouchers: [ClaimedVoucher] { vouchers.filter { !$0.isActive() } }

    var body: some View {
        NavigationStack {
            Group {
                if cards.isEmpty && vouchers.isEmpty {
                    ContentUnavailableView {
                        Label("Your wallet is empty", systemImage: "wallet.pass")
                    } description: {
                        Text("Loyalty cards appear after your first order or booking. Claimed flash-drop vouchers live here too.")
                    } actions: {
                        Button("Find offers") { router.selectedTab = .discover }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            if !activeVouchers.isEmpty {
                                voucherSection("Ready to use", activeVouchers)
                            }
                            if !cards.isEmpty {
                                VStack(alignment: .leading, spacing: 12) {
                                    SectionHeading(title: "Loyalty cards")
                                    ForEach(cards) { card in
                                        LoyaltyCardView(card: card)
                                    }
                                }
                            }
                            if !pastVouchers.isEmpty {
                                voucherSection("Used & expired", pastVouchers)
                            }
                        }
                        .padding()
                    }
                    .background(Color(.systemGroupedBackground))
                }
            }
            .navigationTitle("Wallet")
            .sheet(item: $presentedVoucher) { VoucherView(voucher: $0) }
        }
    }

    private func voucherSection(_ title: String, _ items: [ClaimedVoucher]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: title)
            ForEach(items) { voucher in
                Button { presentedVoucher = voucher } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "ticket.fill")
                            .font(.title2)
                            .foregroundStyle(Color(hex: voucher.accentColor))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(voucher.title).font(.headline).foregroundStyle(.primary)
                            Text(voucher.businessName).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if voucher.isActive() {
                            CountdownText(deadline: voucher.expiresAt, prefix: "")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color(hex: voucher.accentColor))
                        } else {
                            Text(voucher.isUsed ? "Used" : "Expired").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                    .opacity(voucher.isActive() ? 1 : 0.6)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
