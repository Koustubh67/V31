import SwiftUI
import SwiftData

/// "Rewards" tab inside a storefront.
struct LoyaltySection: View {
    let business: Business
    @Query private var cards: [LoyaltyCard]

    init(business: Business) {
        self.business = business
        let businessId = business.id
        _cards = Query(filter: #Predicate<LoyaltyCard> { $0.businessId == businessId })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let card = cards.first {
                LoyaltyCardView(card: card)
            } else if let program = business.loyalty {
                LoyaltyCardView(
                    businessName: business.name, accentHex: business.accentColor,
                    stamps: 0, required: program.requiredStamps, reward: program.reward
                )
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("How it works").font(.headline)
                Label("Order or book with \(business.name) in LocalPulse.", systemImage: "1.circle")
                Label("You earn a stamp when they mark it complete. Pull to refresh in Activity to collect it.", systemImage: "2.circle")
                Label("Fill the card and show your reward at the counter.", systemImage: "3.circle")
            }
            .font(.subheadline)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))

            Text("No account needed: your card is saved on this iPhone only.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

/// Stamp card. Pass a `LoyaltyCard` to enable redeeming.
struct LoyaltyCardView: View {
    let businessName: String
    let accentHex: String
    let stamps: Int
    let required: Int
    let reward: String
    var card: LoyaltyCard?

    @State private var showReward = false

    init(card: LoyaltyCard) {
        self.card = card
        businessName = card.businessName
        accentHex = card.accentColor
        stamps = card.stamps
        required = card.requiredStamps
        reward = card.reward
    }

    init(businessName: String, accentHex: String, stamps: Int, required: Int, reward: String) {
        self.businessName = businessName
        self.accentHex = accentHex
        self.stamps = stamps
        self.required = max(1, required)
        self.reward = reward
    }

    var body: some View {
        let accent = Color(hex: accentHex)
        let filled = min(stamps, required)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(businessName).font(.headline)
                    Text(reward).font(.subheadline).opacity(0.85)
                }
                Spacer()
                Text("\(filled)/\(required)")
                    .font(.title2.weight(.bold))
                    .monospacedDigit()
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: min(required, 6)), spacing: 8) {
                ForEach(0..<required, id: \.self) { index in
                    Circle()
                        .fill(index < filled ? AnyShapeStyle(.white) : AnyShapeStyle(.white.opacity(0.2)))
                        .overlay {
                            Image(systemName: index < filled ? "star.fill" : "star")
                                .font(.callout.weight(.bold))
                                .foregroundStyle(index < filled ? accent : .white.opacity(0.6))
                        }
                        .aspectRatio(1, contentMode: .fit)
                        .frame(maxWidth: 44)
                }
            }

            if let card, card.isRewardReady {
                Button { showReward = true } label: {
                    Label("Redeem reward", systemImage: "gift.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .foregroundStyle(accent)
                        .background(.white, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .background(LinearGradient(colors: [accent, accent.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(businessName) loyalty card, \(filled) of \(required) stamps. Reward: \(reward)")
        .sheet(isPresented: $showReward) {
            if let card { RewardPassView(card: card) }
        }
    }
}

/// Shown to staff when redeeming. Lists the completed visits that earned the stamps so
/// they can be cross-checked against orders/bookings in the console.
private struct RewardPassView: View {
    let card: LoyaltyCard
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var confirmRedeem = false

    var body: some View {
        let accent = Color(hex: card.accentColor)
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 10) {
                        Image(systemName: "gift.fill").font(.system(size: 48)).foregroundStyle(accent)
                        Text(card.reward).font(.title2.weight(.bold)).multilineTextAlignment(.center)
                        Text(card.businessName).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                Section("Earned from") {
                    ForEach(Array(card.earnedFrom.prefix(card.requiredStamps)), id: \.self) { reference in
                        Label(reference, systemImage: "checkmark.circle.fill")
                    }
                }
                Section {
                    Button("Staff: confirm redemption") { confirmRedeem = true }
                        .frame(maxWidth: .infinity)
                } footer: {
                    Text("Ask a staff member to tap this once your reward has been handed over.")
                }
            }
            .navigationTitle("Your reward")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .confirmationDialog("Redeem this reward?", isPresented: $confirmRedeem, titleVisibility: .visible) {
                Button("Redeem") {
                    LoyaltyLedger.redeemReward(on: card)
                    try? context.save()
                    dismiss()
                }
            } message: {
                Text("This uses \(card.requiredStamps) stamps.")
            }
        }
        .tint(accent)
    }
}
