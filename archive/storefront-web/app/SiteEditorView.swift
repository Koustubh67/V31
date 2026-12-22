import SwiftUI

struct SiteEditorView: View {
    @Environment(MerchantSession.self) private var session
    @State private var page: SitePage?
    @State private var isSaving = false
    @State private var confirmUnpublish = false
    @State private var shareItem: ShareItem?
    @State private var copied = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let page {
                editor(Binding(get: { page }, set: { self.page = $0 }))
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Storefront page")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if page == nil {
                page = session.sitePage ?? SitePage.starter(for: session.profile, products: session.products)
            }
        }
        .sheet(item: $shareItem) { ActivityView(items: $0.items).ignoresSafeArea() }
        .errorAlert(message: $errorMessage)
    }

    private func editor(_ page: Binding<SitePage>) -> some View {
        let isLive = session.sitePage?.isPublished == true
        let hasChanges = page.wrappedValue.withoutTimestamps != session.sitePage?.withoutTimestamps
        return Form {
            Section {
                NavigationLink {
                    SitePreview(snapshot: session.makeSnapshot(for: page.wrappedValue), logo: session.logo)
                        .navigationTitle("Preview")
                        .navigationBarTitleDisplayMode(.inline)
                } label: {
                    SitePreviewHeader(snapshot: session.makeSnapshot(for: page.wrappedValue), logo: session.logo)
                }
            } footer: {
                Text("Tap to preview the whole page.")
            }

            Section("Status") {
                if isLive {
                    Label("Live on the web", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                    if let url = session.pageURL {
                        Text(url.absoluteString)
                            .font(.footnote.monospaced())
                            .textSelection(.enabled)
                        HStack {
                            Button(copied ? "Copied" : "Copy link", systemImage: copied ? "checkmark" : "doc.on.doc") {
                                Clipboard.copy(url.absoluteString)
                                copied = true
                            }
                            Spacer()
                            ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
                            Spacer()
                            Link(destination: url) { Label("Open", systemImage: "safari") }
                        }
                        .buttonStyle(.borderless)
                        .labelStyle(.titleAndIcon)
                        .font(.subheadline)
                    } else {
                        Text("Your page link will appear here once this app's web address is set up.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    LabeledContent("Views", value: "\(session.siteStats.views)")
                } else {
                    Label("Not published. Only you can see it.", systemImage: "eye.slash").foregroundStyle(.secondary)
                }
            }

            Section("Look") {
                Picker("Style", selection: page.style) {
                    ForEach(SiteStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Text(page.wrappedValue.style.summary).font(.caption).foregroundStyle(.secondary)
            }

            Section("Words") {
                TextField("Headline", text: page.headline)
                TextField("About your business", text: page.about, axis: .vertical)
                    .lineLimit(3...8)
            }

            Section {
                NavigationLink {
                    ProductSelectionView(selection: page.featuredProductIds, title: "Items on your page")
                } label: {
                    LabeledContent("Items", value: page.wrappedValue.featuredProductIds.isEmpty ? "None" : "\(page.wrappedValue.featuredProductIds.count)")
                }
                Toggle("Show prices", isOn: page.showPrices)
                Toggle("Opening hours", isOn: page.showHours)
                Toggle("Phone and address", isOn: page.showContact)
                Toggle("Offers from live campaigns", isOn: page.showOffers)
            } header: {
                Text("On the page")
            } footer: {
                Text("Only what's in the preview is ever published. Your sales, customers and expenses are never public.")
            }

            if isLive, let url = session.pageURL {
                Section {
                    HStack {
                        Spacer()
                        if let image = QRCode.image(for: url.absoluteString) {
                            Image(uiImage: image).interpolation(.none).resizable().frame(width: 140, height: 140)
                                .accessibilityLabel("QR code for your page")
                        }
                        Spacer()
                    }
                    Button("Share QR sticker for your counter", systemImage: "qrcode") {
                        shareQRSticker(url: url)
                    }
                } header: {
                    Text("QR code")
                } footer: {
                    Text("Print it for your counter, menu or door so customers can save your page.")
                }
            }

            if isLive {
                Section {
                    Button("Unpublish page", role: .destructive) { confirmUnpublish = true }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: isLive ? (hasChanges ? "Update page" : "Page is up to date") : "Publish page",
                          symbol: isLive ? "arrow.triangle.2.circlepath" : "globe",
                          isLoading: isSaving, isEnabled: !isLive || hasChanges) {
                Task { await save(page.wrappedValue, publish: true) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
        .confirmationDialog("Unpublish your page?", isPresented: $confirmUnpublish, titleVisibility: .visible) {
            Button("Unpublish", role: .destructive) { Task { await save(page.wrappedValue, publish: false) } }
        } message: {
            Text("The link and its QR code will stop working until you publish again.")
        }
    }

    private func save(_ page: SitePage, publish: Bool) async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await session.saveSitePage(page, publish: publish)
            self.page = session.sitePage
        } catch {
            errorMessage = error.userMessage
        }
    }

    private func shareQRSticker(url: URL) {
        let sticker = QRSticker(name: session.profile.name, url: url, accent: session.accent)
        let renderer = ImageRenderer(content: sticker)
        renderer.scale = 4
        guard let image = renderer.uiImage, let data = image.pngData() else { return }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("page-qr-sticker.png")
        do {
            try data.write(to: file, options: .atomic)
            shareItem = ShareItem(items: [file])
        } catch {
            errorMessage = "Couldn't create the sticker."
        }
    }
}

private extension SitePage {
    /// For "has anything changed?" checks.
    var withoutTimestamps: SitePage {
        var copy = self
        copy.updatedAt = .distantPast
        copy.publishedAt = nil
        copy.snapshot = nil
        return copy
    }
}

private struct QRSticker: View {
    let name: String
    let url: URL
    let accent: Color

    var body: some View {
        VStack(spacing: 12) {
            Text(name)
                .font(.system(size: 20, weight: .bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
            if let image = QRCode.image(for: url.absoluteString) {
                Image(uiImage: image).interpolation(.none).resizable().frame(width: 200, height: 200)
            }
            Text("Scan for our menu & offers")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(accent, in: Capsule())
        }
        .foregroundStyle(DesignColors.ink)
        .padding(24)
        .frame(width: 280)
        .background(.white)
        .environment(\.colorScheme, .light)
    }
}

// MARK: - Preview (mirrors the published web page)

struct SitePreviewHeader: View {
    let snapshot: PublicPageSnapshot
    let logo: UIImage?

    var body: some View {
        let accent = Color(hex: snapshot.accentColor)
        let onAccent = (UIColor(hex: snapshot.accentColor)?.relativeLuminance ?? 0) > 0.45 ? DesignColors.ink : .white
        let accentHeader = snapshot.style != .minimal
        HStack(spacing: 12) {
            ZStack {
                if let logo {
                    Image(uiImage: logo).resizable().scaledToFill()
                } else {
                    Circle().fill(accentHeader ? onAccent.opacity(0.2) : accent)
                    Text(snapshot.businessName.initials)
                        .font(.headline)
                        .foregroundStyle(accentHeader ? onAccent : .white)
                }
            }
            .frame(width: 44, height: 44)
            .clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(snapshot.businessName).font(.headline).lineLimit(1)
                Text(snapshot.headline).font(.caption).lineLimit(1).opacity(0.85)
            }
            Spacer()
        }
        .foregroundStyle(accentHeader ? onAccent : DesignColors.ink)
        .padding(14)
        .background(accentHeader ? AnyShapeStyle(accent.gradient) : AnyShapeStyle(Color.white),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
        .padding(.vertical, 4)
    }
}

struct SitePreview: View {
    let snapshot: PublicPageSnapshot
    let logo: UIImage?

    private var accent: Color { Color(hex: snapshot.accentColor) }
    private var onAccent: Color {
        (UIColor(hex: snapshot.accentColor)?.relativeLuminance ?? 0) > 0.45 ? DesignColors.ink : .white
    }
    private var isBold: Bool { snapshot.style == .bold }
    private var pageBackground: Color { isBold ? accent : Color(hex: "#F7F7F5") }
    private var cardBackground: Color { isBold ? Color.white.opacity(0.12) : .white }
    private var text: Color { isBold ? onAccent : DesignColors.ink }
    private var secondaryText: Color { isBold ? onAccent.opacity(0.8) : Color(hex: "#57534E") }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                if !snapshot.about.isEmpty {
                    Text(snapshot.about).font(.body).foregroundStyle(secondaryText)
                }
                contactButtons
                if !snapshot.offers.isEmpty { offers }
                if !snapshot.items.isEmpty { items }
                if !snapshot.openingHours.isEmpty || !snapshot.address.isEmpty { visit }
                Text("Made with LocalPulse")
                    .font(.caption2)
                    .foregroundStyle(secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
            .padding(16)
        }
        .background(pageBackground)
        .environment(\.colorScheme, .light)
    }

    private var header: some View {
        let accentHeader = snapshot.style == .classic
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                ZStack {
                    if let logo {
                        Image(uiImage: logo).resizable().scaledToFill()
                    } else {
                        Circle().fill(accentHeader || isBold ? onAccent.opacity(0.2) : accent)
                        Text(snapshot.businessName.initials).font(.title3.weight(.bold))
                            .foregroundStyle(accentHeader || isBold ? onAccent : .white)
                    }
                }
                .frame(width: 56, height: 56)
                .clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(snapshot.businessName).font(.title2.weight(.bold))
                    Text([snapshot.category, snapshot.city].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline).opacity(0.8)
                }
            }
            Text(snapshot.headline).font(isBold ? .title.weight(.heavy) : .title3.weight(.semibold))
            if !snapshot.tagline.isEmpty && snapshot.tagline != snapshot.headline {
                Text(snapshot.tagline).font(.subheadline).opacity(0.85)
            }
        }
        .foregroundStyle(accentHeader || isBold ? onAccent : text)
        .padding(accentHeader ? 18 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if accentHeader {
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(accent.gradient)
            }
        }
    }

    @ViewBuilder
    private var contactButtons: some View {
        let hasPhone = !snapshot.phone.isEmpty
        let hasAddress = !snapshot.address.isEmpty
        if hasPhone || hasAddress {
            HStack(spacing: 10) {
                if hasPhone { pill("Call", "phone.fill") }
                if hasAddress { pill("Directions", "map.fill") }
            }
        }
    }

    private func pill(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isBold ? accent : onAccent)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(isBold ? AnyShapeStyle(onAccent) : AnyShapeStyle(accent), in: Capsule())
    }

    private var offers: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Offers").font(.headline).foregroundStyle(text)
            ForEach(Array(snapshot.offers.enumerated()), id: \.offset) { _, offer in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(offer.headline).font(.subheadline.weight(.semibold))
                        Spacer()
                        if !offer.offerText.isEmpty {
                            Text(offer.offerText).font(.subheadline.weight(.heavy)).foregroundStyle(isBold ? text : accent)
                        }
                    }
                    if !offer.details.isEmpty { Text(offer.details).font(.caption).foregroundStyle(secondaryText) }
                    Text("Valid till \(offer.validUntil.formatted(.dateTime.day().month(.wide)))")
                        .font(.caption2).foregroundStyle(secondaryText)
                }
                .foregroundStyle(text)
                .padding(12)
                .background(cardBackground, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private var items: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Menu & prices").font(.headline).foregroundStyle(text)
            VStack(spacing: 0) {
                ForEach(Array(snapshot.items.enumerated()), id: \.offset) { index, item in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name)
                            if let detail = item.detail { Text(detail).font(.caption).foregroundStyle(secondaryText) }
                        }
                        Spacer()
                        if let price = item.price {
                            Text(price.money(snapshot.currency)).fontWeight(.semibold).monospacedDigit()
                        }
                    }
                    .foregroundStyle(text)
                    .padding(.vertical, 10)
                    if index < snapshot.items.count - 1 { Divider() }
                }
            }
            .padding(.horizontal, 12)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var visit: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Visit us").font(.headline)
            if !snapshot.openingHours.isEmpty { Label(snapshot.openingHours, systemImage: "clock") }
            if !snapshot.address.isEmpty { Label(snapshot.address, systemImage: "mappin.and.ellipse") }
        }
        .font(.subheadline)
        .foregroundStyle(text)
    }
}
