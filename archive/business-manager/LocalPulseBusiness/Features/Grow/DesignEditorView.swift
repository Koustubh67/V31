import SwiftUI
import PhotosUI

struct DesignEditorView: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var campaign: Campaign
    @State private var saved: Campaign?
    @State private var photo: UIImage?
    @State private var photoItem: PhotosPickerItem?
    @State private var photoChanged = false
    @State private var isSaving = false
    @State private var isExporting = false
    @State private var shareItem: ShareItem?
    @State private var confirmDiscard = false
    @State private var confirmDelete = false
    @State private var savedToPhotos = false
    @State private var errorMessage: String?

    init(campaign: Campaign, isNew: Bool) {
        _campaign = State(initialValue: campaign)
        _saved = State(initialValue: isNew ? nil : campaign)
    }

    private var isNew: Bool { saved == nil }
    private var hasChanges: Bool { saved != campaign || photoChanged }

    private var context: DesignContext {
        var context = session.designContext(for: campaign, includeStoredPhoto: false)
        context.photo = campaign.style == .spotlight ? photo : nil
        return context
    }

    var body: some View {
        VStack(spacing: 0) {
            FittedDesign(context: context, maxHeight: 230)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(Color(.systemGroupedBackground))
                .animation(.snappy, value: campaign.format)
            Divider()
            form
        }
        .navigationTitle(isNew ? "New design" : "Edit design")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(hasChanges ? "Cancel" : "Done") {
                    if hasChanges { confirmDiscard = true } else { dismiss() }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { Task { if await save() { dismiss() } } }
                    .disabled(isSaving || (!hasChanges && !isNew))
            }
        }
        .task {
            if photo == nil, let id = saved?.id { photo = session.storedPhoto(for: id) }
        }
        .onChange(of: photoItem) { _, item in
            Task { await loadPhoto(item) }
        }
        .sheet(item: $shareItem) { item in
            ActivityView(items: item.items).ignoresSafeArea()
        }
        .confirmationDialog("Discard your changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive) { dismiss() }
        }
        .confirmationDialog("Delete this campaign?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task {
                    do { try await session.deleteCampaign(campaign); dismiss() } catch { errorMessage = error.userMessage }
                }
            }
        } message: {
            Text("Sales tagged with it keep their amounts.")
        }
        .alert("Saved to Photos", isPresented: $savedToPhotos) {
            Button("OK", role: .cancel) {}
        }
        .errorAlert(message: $errorMessage)
    }

    // MARK: Form

    private var form: some View {
        Form {
            Section("Format") {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(DesignFormat.allCases) { format in
                                FilterChip(title: format.title, symbol: format.symbol, isSelected: campaign.format == format) {
                                    campaign.format = format
                                }
                                .id(format)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .onAppear { proxy.scrollTo(campaign.format, anchor: .center) }
                }
                Text(campaign.format.usage + " · \(Int(campaign.format.exportPixelSize.width))×\(Int(campaign.format.exportPixelSize.height)) px")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Style") {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .bottom, spacing: 14) {
                            ForEach(DesignStyle.allCases) { style in
                                StyleOption(context: styled(style), title: style.title, isSelected: campaign.style == style) {
                                    campaign.style = style
                                    applyStyleDefaults(style)
                                }
                                .id(style)
                            }
                        }
                        .padding(6)
                    }
                    .onAppear { proxy.scrollTo(campaign.style, anchor: .center) }
                }
                Text(campaign.style.summary).font(.caption).foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(DesignPaletteID.allCases) { palette in
                            PaletteSwatch(colors: DesignColors.resolve(palette, style: .boldOffer, brandHex: session.profile.accentColor),
                                          title: palette.title, isSelected: campaign.palette == palette) {
                                campaign.palette = palette
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            Section("Words") {
                TextField("Headline", text: $campaign.headline)
                TextField("Subheadline", text: $campaign.subheadline)
                TextField("Offer, e.g. 20% OFF or ₹99", text: $campaign.offerText)
                TextField("Details, e.g. valid on weekdays", text: $campaign.details, axis: .vertical)
                TextField("Call to action, e.g. Visit us today", text: $campaign.callToAction)
            }

            if campaign.style == .spotlight {
                Section {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(photo == nil ? "Choose a photo" : "Change photo", systemImage: "photo")
                    }
                    if photo != nil {
                        Button("Remove photo", role: .destructive) {
                            photo = nil
                            photoItem = nil
                            photoChanged = true
                        }
                    }
                } header: {
                    Text("Photo")
                } footer: {
                    Text("Photos stay on this iPhone. They're only used in the images you export.")
                }
            }

            if campaign.style == .priceBoard {
                Section {
                    NavigationLink {
                        ProductSelectionView(selection: $campaign.featuredProductIds, title: "Price list items")
                    } label: {
                        LabeledContent("Items", value: campaign.featuredProductIds.isEmpty ? "Whole catalogue" : "\(campaign.featuredProductIds.count) selected")
                    }
                } header: {
                    Text("Price list")
                } footer: {
                    Text("Prices come from your catalogue, so update them there.")
                }
            }

            Section {
                Toggle("Show phone and address", isOn: $campaign.showContact)
            } footer: {
                Text("Add them in Settings → Business details if you haven't yet.")
            }

            Section {
                TextField("Name (only you see this)", text: $campaign.title)
                TextField("Where is it? e.g. MG Road hoarding", text: $campaign.placement)
                HStack {
                    Text("Cost (\(Locale.current.currencySymbol(for: session.currency)))")
                    Spacer()
                    DecimalField("0", value: $campaign.spend.optional)
                }
                DatePicker("Starts", selection: startBinding, displayedComponents: .date)
                DatePicker("Ends", selection: endBinding, in: campaign.startDate..., displayedComponents: .date)
            } header: {
                Text("Campaign")
            } footer: {
                Text("Printing, hoarding rent or ad spend. Insights compares it with the sales you tag with this campaign.")
            }

            if let saved {
                Section("Status") {
                    LabeledContent("Status", value: saved.status().title)
                }
            }

            Section {
                Button {
                    Task { await export(share: true) }
                } label: {
                    HStack {
                        Label(campaign.format == .banner ? "Share for printing" : "Share", systemImage: "square.and.arrow.up")
                        if isExporting { Spacer(); ProgressView() }
                    }
                }
                Button {
                    Task { await export(share: false) }
                } label: {
                    Label("Save to Photos", systemImage: "photo.badge.arrow.down")
                }
            } header: {
                Text("Export")
            } footer: {
                Text("Saves the design first. Exports a \(Int(campaign.format.exportPixelSize.width))×\(Int(campaign.format.exportPixelSize.height)) px PNG\(campaign.format == .banner ? ", sharp enough for flex and vinyl hoardings" : "").")
            }
            .disabled(isExporting || isSaving)

            if !isNew {
                Section {
                    Button("Delete campaign", role: .destructive) { confirmDelete = true }
                }
            }
        }
    }

    // MARK: Helpers

    private func styled(_ style: DesignStyle) -> DesignContext {
        var context = context
        context.campaign.style = style
        context.photo = style == .spotlight ? photo : nil
        return context
    }

    private func applyStyleDefaults(_ style: DesignStyle) {
        if style == .priceBoard, campaign.headline.trimmed.isEmpty || campaign.headline == "Special Offer" {
            campaign.headline = session.profile.category.isServiceLed ? "Our Services" : "Our Menu"
        }
    }

    private var startBinding: Binding<Date> {
        Binding(get: { campaign.startDate }, set: { newValue in
            campaign.startDate = Calendar.current.startOfDay(for: newValue)
            if campaign.endDate < campaign.startDate { campaign.endDate = endOfDay(campaign.startDate) }
        })
    }

    private var endBinding: Binding<Date> {
        Binding(get: { campaign.endDate }, set: { campaign.endDate = endOfDay($0) })
    }

    private func endOfDay(_ date: Date) -> Date {
        let start = Calendar.current.startOfDay(for: date)
        return Calendar.current.date(byAdding: DateComponents(day: 1, second: -1), to: start) ?? date
    }

    private func loadPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        do {
            if let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                photo = image.resized(maxDimension: 2000)
                photoChanged = true
            }
        } catch {
            errorMessage = "Couldn't load that photo."
        }
    }

    @discardableResult
    private func save() async -> Bool {
        isSaving = true
        defer { isSaving = false }
        do {
            try await session.saveCampaign(campaign)
            if photoChanged {
                session.setPhoto(photo, for: campaign.id)
                photoChanged = false
            }
            if let stored = session.campaign(id: campaign.id) {
                campaign = stored
                saved = stored
            }
            return true
        } catch {
            errorMessage = error.userMessage
            return false
        }
    }

    private func export(share: Bool) async {
        if hasChanges || isNew {
            guard await save() else { return }
        }
        isExporting = true
        defer { isExporting = false }
        // Let the spinner render before the (synchronous) high-resolution render.
        try? await Task.sleep(for: .milliseconds(50))
        if share {
            guard let url = DesignExporter.pngFile(context) else {
                errorMessage = "Couldn't create the image."
                return
            }
            shareItem = ShareItem(items: [url])
        } else {
            guard let image = DesignExporter.image(context) else {
                errorMessage = "Couldn't create the image."
                return
            }
            UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
            savedToPhotos = true
        }
    }
}

private struct StyleOption: View {
    let context: DesignContext
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                DesignThumbnail(context: context, height: context.campaign.format.isWide ? 48 : 90)
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(isSelected ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(Color.clear), lineWidth: 2.5)
                            .padding(-4)
                    }
                Text(title)
                    .font(.caption.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct PaletteSwatch: View {
    let colors: DesignColors
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                ZStack {
                    Circle().fill(LinearGradient(colors: colors.background, startPoint: .topLeading, endPoint: .bottomTrailing))
                    Circle().fill(colors.badge).frame(width: 12, height: 12).offset(x: 9, y: 9)
                }
                .frame(width: 38, height: 38)
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.12)))
                .overlay(Circle().strokeBorder(isSelected ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(Color.clear), lineWidth: 2.5).padding(-4))
                Text(title).font(.caption2).foregroundStyle(isSelected ? .primary : .secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) colours")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Multi-select of catalogue items, kept in catalogue order.
struct ProductSelectionView: View {
    @Environment(MerchantSession.self) private var session
    @Binding var selection: [String]
    let title: String

    var body: some View {
        List {
            Section {
                ForEach(session.activeProducts) { product in
                    Button {
                        if selection.contains(product.id) {
                            selection.removeAll { $0 == product.id }
                        } else {
                            let order = session.activeProducts.map(\.id)
                            selection = order.filter { selection.contains($0) || $0 == product.id }
                        }
                    } label: {
                        HStack {
                            Image(systemName: selection.contains(product.id) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selection.contains(product.id) ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                                .font(.title3)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(product.name).foregroundStyle(.primary)
                                Text(product.category).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(product.price.money(session.currency)).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                    .accessibilityAddTraits(selection.contains(product.id) ? .isSelected : [])
                }
            } footer: {
                Text(selection.isEmpty ? "Nothing selected: your whole active catalogue is shown." : "\(selection.count) selected.")
            }
        }
        .navigationTitle(title)
        .toolbar {
            Button(selection.isEmpty ? "Select all" : "Clear") {
                selection = selection.isEmpty ? session.activeProducts.map(\.id) : []
            }
        }
    }
}
