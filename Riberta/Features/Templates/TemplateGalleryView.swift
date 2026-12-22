import SwiftUI

/// What a gallery shows.
enum GallerySource: Hashable {
    /// Everything, for a chosen size (with a blank canvas first).
    case format(DesignFormat)
    case category(TemplateCategory)
    /// A festival's templates, by festival ID.
    case festival(String)
}

/// A grid of live template previews, already filled in with the business's name, phone, colour
/// and language. Tapping one makes it a new design and opens the editor.
struct TemplateGalleryView: View {
    @Environment(MerchantSession.self) private var session
    let source: GallerySource
    let open: (Design) -> Void

    @State private var format: DesignFormat = .square
    @State private var previews: [Preview] = []

    struct Preview: Identifiable {
        let id: String
        let title: String
        let design: Design
    }

    private var title: String {
        switch source {
        // Follows the size picked in the chips, not the one the gallery opened with.
        case .format: format.title
        case .category(let category): category.title
        case .festival(let id): Festivals.festival(id)?.name ?? "Festival"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                formatPicker
                if case .festival(let id) = source, let festival = Festivals.festival(id) {
                    festivalNote(festival)
                }
                grid
            }
            .padding(.bottom, 32)
        }
        .background(Theme.background)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { LanguageMenu() }
        }
        .onAppear {
            if case .format(let initial) = source, previews.isEmpty { format = initial }
        }
        .task(id: PreviewKey(format: format, profile: session.profile, logo: session.logoRevision)) {
            previews = makePreviews()
        }
    }

    private struct PreviewKey: Equatable {
        let format: DesignFormat
        let profile: BusinessProfile
        let logo: Int
    }

    // MARK: Pieces

    /// One tidy row that fits the screen: an icon over a short name, the selected size highlighted.
    private var formatPicker: some View {
        HStack(spacing: 6) {
            ForEach(DesignFormat.allCases) { item in
                let selected = item == format
                Button { withAnimation(.snappy(duration: 0.2)) { format = item } } label: {
                    VStack(spacing: 4) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 15, weight: .semibold))
                        Text(shortName(item))
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .foregroundStyle(selected ? Color.white : Theme.muted)
                    .background(selected ? Theme.brandFill : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("size-\(item.rawValue)")
            }
        }
        .padding(4)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1) }
        .padding(.horizontal, Theme.gutter)
        .padding(.top, 8)
    }

    private func shortName(_ format: DesignFormat) -> String {
        switch format {
        case .square: "Post"
        case .portrait: "Portrait"
        case .story: "Story"
        case .poster: "Poster"
        case .banner: "Banner"
        }
    }

    private func festivalNote(_ festival: Festival) -> some View {
        HStack(spacing: 10) {
            Text(festival.emoji).font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Text(festival.name).font(.subheadline.weight(.semibold))
                if let date = Festivals.nextDate(of: festival) {
                    Text(date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
            Spacer()
        }
        .padding(.horizontal, Theme.gutter)
    }

    private var columns: [GridItem] {
        let count = format == .banner ? 1 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: count)
    }

    private var grid: some View {
        LazyVGrid(columns: columns, spacing: 18) {
            ForEach(previews) { preview in
                Button { open(fresh(preview.design)) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        if preview.id == "blank" {
                            BlankTile(format: format)
                        } else {
                            FittedDesignThumbnail(design: preview.design)
                                .shadow(color: .black.opacity(0.08), radius: 8, y: 4)
                        }
                        Text(preview.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel(preview.title)
                .accessibilityIdentifier("template-\(preview.id)")
            }
        }
        .padding(.horizontal, Theme.gutter)
    }

    // MARK: Building

    private func makePreviews() -> [Preview] {
        let ctx = session.templateContext(format: format)
        func preview(_ template: DesignTemplate, titled title: String? = nil) -> Preview {
            Preview(id: template.id, title: title ?? template.title, design: template.makeDesign(ctx))
        }
        switch source {
        case .format:
            var list = [Preview(id: "blank", title: "Blank", design: TemplateLibrary.blank(format: format, language: ctx.language))]
            let soon = Festivals.upcoming(country: session.profile.country, region: session.profile.region).prefix(2)
            for item in soon {
                for template in TemplateLibrary.templates(for: item.festival).prefix(2) {
                    list.append(preview(template, titled: "\(item.festival.name) · \(template.title)"))
                }
            }
            list += TemplateLibrary.generic.map { preview($0) }
            return list
        case .category(let category):
            return TemplateLibrary.templates(in: category).map { preview($0) }
        case .festival(let id):
            guard let festival = Festivals.festival(id) else { return [] }
            return TemplateLibrary.templates(for: festival).map { preview($0) }
        }
    }

    /// A new copy with its own IDs, so opening the same template twice makes two designs.
    private func fresh(_ design: Design) -> Design {
        var copy = design
        copy.id = UUID().uuidString
        copy.createdAt = .now
        copy.updatedAt = .now
        return copy
    }
}

private struct BlankTile: View {
    let format: DesignFormat

    var body: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.white)
            .aspectRatio(CGFloat(1 / format.aspect), contentMode: .fit)
            .overlay {
                VStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.title2.weight(.semibold))
                    Text("Start blank")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(Color(rgb: 0x4F46E5))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    .foregroundStyle(Color(rgb: 0x4F46E5).opacity(0.5))
            }
    }
}
