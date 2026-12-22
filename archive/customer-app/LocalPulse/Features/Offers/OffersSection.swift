import SwiftUI
import SwiftData

struct OffersSection: View {
    let model: StorefrontViewModel
    let business: Business

    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var context
    @Query private var vouchers: [ClaimedVoucher]
    @State private var claimingOfferId: String?
    @State private var presentedVoucher: ClaimedVoucher?
    @State private var errorMessage: String?

    init(model: StorefrontViewModel, business: Business) {
        self.model = model
        self.business = business
        let businessId = business.id
        _vouchers = Query(filter: #Predicate<ClaimedVoucher> { $0.businessId == businessId })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "Flash drops", subtitle: "Claim a voucher, then show it at the counter.")
            if model.offers.isEmpty {
                ContentUnavailableView("No live offers", systemImage: "bolt.slash",
                                       description: Text("Favourite \(business.name) and check back — drops are short and sweet."))
            } else {
                ForEach(model.offers) { offer in
                    OfferCard(
                        offer: offer,
                        voucher: vouchers.first { $0.offerId == offer.id },
                        isClaiming: claimingOfferId == offer.id,
                        onClaim: { Task { await claim(offer) } },
                        onShowVoucher: { presentedVoucher = $0 }
                    )
                }
            }
        }
        .sheet(item: $presentedVoucher) { voucher in
            VoucherView(voucher: voucher)
                .presentationDetents([.large])
        }
        .errorAlert("Couldn't claim offer", message: $errorMessage)
    }

    private func claim(_ offer: FlashOffer) async {
        claimingOfferId = offer.id
        defer { claimingOfferId = nil }
        do {
            let receipt = try await environment.service.claim(offer)
            let voucher = ClaimedVoucher(receipt: receipt, offer: offer, business: business)
            context.insert(voucher)
            try? context.save()
            model.applyClaim(to: offer.id)
            presentedVoucher = voucher
        } catch {
            errorMessage = error.customerMessage
            await model.reloadOffers(using: environment.service)
        }
    }
}

private struct OfferCard: View {
    let offer: FlashOffer
    let voucher: ClaimedVoucher?
    let isClaiming: Bool
    let onClaim: () -> Void
    let onShowVoucher: (ClaimedVoucher) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Image(systemName: "bolt.fill")
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(.tint, in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 3) {
                    Text(offer.title).font(.headline)
                    if !offer.details.isEmpty {
                        Text(offer.details).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }

            HStack {
                Label { CountdownText(deadline: offer.expiresAt) } icon: { Image(systemName: "timer") }
                Spacer()
                Text(offer.isSoldOut ? "All claimed" : "\(offer.remainingCount) left")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)

            if let voucher {
                Button { onShowVoucher(voucher) } label: {
                    Label(voucher.isUsed ? "Voucher used" : "Show my voucher", systemImage: "qrcode")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
            } else {
                PrimaryButton(title: offer.isSoldOut ? "All claimed" : "Claim offer",
                              isLoading: isClaiming,
                              isEnabled: offer.isClaimable(),
                              action: onClaim)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
    }
}

struct VoucherView: View {
    @Bindable var voucher: ClaimedVoucher
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    var body: some View {
        let accent = Color(hex: voucher.accentColor)
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Text(voucher.businessName).font(.headline).foregroundStyle(accent)
                    Text(voucher.title).font(.title2.weight(.bold)).multilineTextAlignment(.center)

                    if let image = QRCode.image(for: voucher.qrPayload) {
                        Image(uiImage: image)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 240)
                            .padding(16)
                            .background(.white, in: RoundedRectangle(cornerRadius: 16))
                            .opacity(voucher.isActive() ? 1 : 0.3)
                            .accessibilityLabel("Voucher QR code")
                    }

                    Text(voucher.code)
                        .font(.system(size: 34, weight: .bold, design: .monospaced))
                        .kerning(6)
                        .textSelection(.enabled)

                    Group {
                        if voucher.isUsed {
                            StatusPill(text: "Used", symbol: "checkmark.seal.fill", tint: .secondary)
                        } else if voucher.expiresAt <= .now {
                            StatusPill(text: "Expired", symbol: "clock.badge.xmark", tint: .secondary)
                        } else {
                            CountdownText(deadline: voucher.expiresAt, prefix: "Valid for")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(accent)
                        }
                    }

                    Text("Show this screen at the counter. Staff can verify the code against the claim record.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    if voucher.isActive() {
                        Button("Mark as used") {
                            voucher.isUsed = true
                            try? context.save()
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .tint(accent)
    }
}
