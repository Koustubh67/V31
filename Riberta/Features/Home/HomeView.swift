import SwiftUI

/// The Create tab: pick a size, a coming festival or a kind of template.
struct HomeView: View {
    @Environment(MerchantSession.self) private var session
    @Binding var tab: AppTab
    let open: (Design) -> Void

    private var upcoming: [(festival: Festival, date: Date)] {
        Festivals.upcoming(country: session.profile.country, region: session.profile.region)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    if session.isDemo && !DemoBanner.isHidden { DemoBanner() }
                    formats
                    if !upcoming.isEmpty { comingUp }
                    categories
                    if !session.designs.isEmpty { recent }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 32)
            }
            .background(Theme.background)
            // Large, like My designs and Brand.
            .navigationTitle("Create")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { LanguageMenu() }
            }
            .navigationDestination(for: GallerySource.self) { source in
                TemplateGalleryView(source: source, open: open)
            }
            .navigationDestination(for: FestivalListRoute.self) { _ in
                FestivalListView()
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Under the large "Create" title, so a step smaller than it.
            Text(session.profile.name)
                .font(.system(.title2, design: .rounded, weight: .heavy))
                .lineLimit(2)
            Text("What are we making today?")
                .font(.callout.weight(.medium))
                .foregroundStyle(Theme.muted)
        }
    }

    // MARK: Sizes

    private var formats: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Start a design")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(DesignFormat.allCases) { format in
                        NavigationLink(value: GallerySource.format(format)) {
                            FormatCard(format: format)
                        }
                        .buttonStyle(PressableButtonStyle())
                        .accessibilityIdentifier("format-\(format.rawValue)")
                    }
                }
                .padding(.horizontal, Theme.gutter)
            }
            .padding(.horizontal, -Theme.gutter)
        }
    }

    // MARK: Festivals

    private var comingUp: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                SectionHeader(title: "Coming up",
                              subtitle: "Festivals in \(session.profile.countryInfo.region(session.profile.region)?.name ?? session.profile.countryInfo.name)")
                NavigationLink("All festivals", value: FestivalListRoute())
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.brand)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(upcoming, id: \.festival.id) { item in
                        NavigationLink(value: GallerySource.festival(item.festival.id)) {
                            FestivalCard(festival: item.festival, date: item.date)
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }
                .padding(.horizontal, Theme.gutter)
            }
            .padding(.horizontal, -Theme.gutter)
        }
    }

    // MARK: Categories

    private var categories: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Templates")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(TemplateCategory.allCases) { category in
                    Group {
                        if category == .festival {
                            NavigationLink(value: FestivalListRoute()) { CategoryTile(category: category) }
                        } else {
                            NavigationLink(value: GallerySource.category(category)) { CategoryTile(category: category) }
                        }
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityIdentifier("category-\(category.rawValue)")
                }
            }
        }
    }

    // MARK: Recent

    private var recent: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Recent designs", actionTitle: "See all") { tab = .designs }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(session.designs.prefix(8)) { design in
                        Button { open(design) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                DesignThumbnail(design: design, width: thumbnailWidth(design))
                                    .frame(height: 150, alignment: .top)
                                Text(design.name)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                    .frame(width: max(thumbnailWidth(design), 100), alignment: .leading)
                            }
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }
                .padding(.horizontal, Theme.gutter)
            }
            .padding(.horizontal, -Theme.gutter)
        }
    }

    /// Previews share a height of 150 points.
    private func thumbnailWidth(_ design: Design) -> CGFloat {
        min(150 / design.format.aspect, 300)
    }
}

// MARK: - Pieces

struct FormatCard: View {
    let format: DesignFormat

    /// Each size gets its own palette colour pair.
    private var tint: [Color] {
        switch format {
        case .square: [Color(rgb: 0x1D5EFF), Color(rgb: 0x4F8BFF)]
        case .portrait: [Color(rgb: 0x1E6091), Color(rgb: 0x2FA4D9)]
        case .story: [Color(rgb: 0x16A34A), Color(rgb: 0x1ED760)]
        case .poster: [Color(rgb: 0xB8921F), Color(rgb: 0xD4AF37)]
        case .banner: [Color(rgb: 0x1D5EFF), Color(rgb: 0x1ED760)]
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                LinearGradient(colors: tint, startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(.white.opacity(0.18)).frame(width: 80).offset(x: 48, y: -40)
                // A little poster in this size, with its own picture.
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(.white)
                    .overlay { art }
                    .frame(width: shapeSize.width, height: shapeSize.height)
                    .shadow(color: .black.opacity(0.28), radius: 8, y: 4)
                    .rotationEffect(.degrees(-4))
            }
            .frame(width: 136, height: 104)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            HStack(alignment: .center, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(format.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(format.subtitle)
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "plus")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(tint[0], in: Circle())
            }
            .frame(width: 136, height: 34)
        }
        .padding(10)
        .frame(width: 156, height: 178)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1)
        }
    }

    /// What's drawn on each mini poster, so the sizes look different from each other.
    @ViewBuilder private var art: some View {
        switch format {
        case .square:
            VStack(spacing: 4) {
                Image(systemName: "tag.fill").font(.title3).foregroundStyle(tint[0])
                Text("50%").font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(tint[0])
                Capsule().fill(tint[0].opacity(0.3)).frame(width: 34, height: 4)
            }
        case .portrait:
            VStack(spacing: 4) {
                Image(systemName: "fork.knife").font(.title3).foregroundStyle(tint[0])
                Capsule().fill(tint[0]).frame(width: 30, height: 5)
                Capsule().fill(tint[0].opacity(0.3)).frame(width: 40, height: 4)
                Capsule().fill(tint[0].opacity(0.3)).frame(width: 34, height: 4)
            }
        case .story:
            VStack(spacing: 6) {
                Image(systemName: "play.circle.fill").font(.title3).foregroundStyle(tint[0])
                Capsule().fill(tint[0]).frame(width: 26, height: 5)
                Capsule().fill(tint[0].opacity(0.3)).frame(width: 20, height: 4)
            }
        case .poster:
            VStack(spacing: 4) {
                Image(systemName: "sparkles").font(.title3).foregroundStyle(tint[0])
                Text("SALE").font(.system(size: 12, weight: .black)).foregroundStyle(tint[0])
                Capsule().fill(tint[0].opacity(0.3)).frame(width: 36, height: 4)
                Capsule().fill(tint[0].opacity(0.3)).frame(width: 28, height: 4)
            }
        case .banner:
            HStack(spacing: 6) {
                Image(systemName: "megaphone.fill").foregroundStyle(tint[0])
                Text("OPEN").font(.system(size: 12, weight: .black)).foregroundStyle(tint[0])
            }
        }
    }

    private var shapeSize: CGSize {
        let maxW: CGFloat = 92, maxH: CGFloat = 80
        let ratio = CGFloat(format.aspect)
        let width = min(maxW, maxH / ratio)
        return CGSize(width: width, height: width * ratio)
    }
}

struct FestivalCard: View {
    let festival: Festival
    let date: Date

    private var daysAway: String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: date).day ?? 0
        switch days {
        case 0: return "Today"
        case 1: return "Tomorrow"
        default: return "In \(days) days"
        }
    }

    var body: some View {
        let colors = festival.colors.prefix(2).map { Color(hex: $0) }
        let urgent = daysAway == "Today" || daysAway == "Tomorrow"
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text(festival.emoji)
                    .font(.system(size: 30))
                    .frame(width: 54, height: 54)
                    .background(.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.3), lineWidth: 1)
                    }
                Spacer(minLength: 0)
                Text(daysAway)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(urgent ? Color(rgb: 0x081130) : .white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(urgent ? AnyShapeStyle(Color(rgb: 0xD4AF37)) : AnyShapeStyle(.black.opacity(0.35)), in: Capsule())
            }
            Spacer(minLength: 8)
            Text(festival.name)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            HStack(spacing: 4) {
                Image(systemName: "calendar")
                Text(date.formatted(.dateTime.day().month(.abbreviated)))
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white.opacity(0.85))
            .padding(.top, 2)
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
        .padding(12)
        .frame(width: 168, height: 168, alignment: .leading)
        .background {
            ZStack {
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(.white.opacity(0.14)).frame(width: 110).offset(x: 62, y: -58)
                // Keeps white text readable on light festival colours.
                LinearGradient(colors: [.clear, .black.opacity(0.5)], startPoint: .center, endPoint: .bottom)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: (colors.first ?? .clear).opacity(0.35), radius: 10, y: 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(festival.name), \(date.formatted(date: .long, time: .omitted)), \(daysAway)")
    }
}

struct CategoryTile: View {
    let category: TemplateCategory

    private var symbol: String {
        switch category {
        case .sale: "tag.fill"
        case .festival: "party.popper.fill"
        case .newArrival: "bag.fill"
        case .opening: "megaphone.fill"
        case .food: "fork.knife"
        case .product: "star.fill"
        case .services: "box.truck.fill"
        case .hiring: "person.badge.plus"
        case .notice: "pin.fill"
        case .thanks: "heart.fill"
        }
    }

    private var tint: [Color] {
        switch category {
        case .sale: [Color(rgb: 0xE5484D), Color(rgb: 0xFF7A59)]
        case .festival: [Color(rgb: 0xD4AF37), Color(rgb: 0xF2D272)]
        case .newArrival: [Color(rgb: 0x1D5EFF), Color(rgb: 0x5B8CFF)]
        case .opening: [Color(rgb: 0x8B5CF6), Color(rgb: 0xB794FF)]
        case .food: [Color(rgb: 0xF97316), Color(rgb: 0xFDBA4D)]
        case .product: [Color(rgb: 0x1E6091), Color(rgb: 0x2FA4D9)]
        case .services: [Color(rgb: 0x0EA5A4), Color(rgb: 0x34D3C1)]
        case .hiring: [Color(rgb: 0x16A34A), Color(rgb: 0x1ED760)]
        case .notice: [Color(rgb: 0x64748B), Color(rgb: 0x94A3B8)]
        case .thanks: [Color(rgb: 0xEC4899), Color(rgb: 0xF9A8D4)]
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(LinearGradient(colors: tint, startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: tint[0].opacity(0.35), radius: 6, y: 3)
            Text(category.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .lineLimit(2)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.muted)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1)
        }
    }
}

/// Switches the language new templates are written in.
struct LanguageMenu: View {
    @Environment(MerchantSession.self) private var session

    var body: some View {
        let profile = session.profile
        let preferred = profile.countryInfo.languages(in: profile.region)
        let others = TemplateLanguage.all.filter { !preferred.contains($0.code) }
        Menu {
            Section("Template language") {
                ForEach(preferred.map { TemplateLanguage.with(code: $0) } + others) { language in
                    Button {
                        Task { await set(language.code) }
                    } label: {
                        if language.code == profile.language {
                            Label("\(language.nativeName) · \(language.name)", systemImage: "checkmark")
                        } else {
                            Text("\(language.nativeName) · \(language.name)")
                        }
                    }
                }
            }
        } label: {
            // An HStack, because toolbars show only the icon of a Label.
            HStack(spacing: 5) {
                Image(systemName: "character.bubble")
                Text(profile.languageInfo.nativeName)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.brand)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .overlay { Capsule().strokeBorder(Theme.brand.opacity(0.4), lineWidth: 1) }
        }
        .accessibilityLabel("Template language, \(profile.languageInfo.name)")
        .accessibilityIdentifier("language-menu")
    }

    private func set(_ code: String) async {
        var profile = session.profile
        profile.language = code
        try? await session.saveProfile(profile)
    }
}

struct FestivalListRoute: Hashable {}

/// Every festival celebrated where the business is, soonest first.
struct FestivalListView: View {
    @Environment(MerchantSession.self) private var session
    @State private var showAll = false

    var body: some View {
        let profile = session.profile
        let local = Festivals.celebrated(country: profile.country, region: profile.region)
        let list = showAll ? Festivals.all.sorted { $0.name < $1.name } : local
        List {
            Group {
                Section {
                    ForEach(list) { festival in
                        NavigationLink(value: GallerySource.festival(festival.id)) {
                            HStack(spacing: 12) {
                                Text(festival.emoji)
                                    .font(.title2)
                                    .frame(width: 44, height: 44)
                                    .background(LinearGradient(colors: festival.colors.prefix(2).map { Color(hex: $0) },
                                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(festival.name).font(.body.weight(.medium))
                                    if let date = Festivals.nextDate(of: festival) {
                                        Text(date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year()))
                                            .font(.caption)
                                            .foregroundStyle(Theme.muted)
                                    }
                                }
                            }
                        }
                    }
                } footer: {
                    Text(showAll ? "Every festival in the app." : "Festivals celebrated in \(profile.placeTitle). Dates of lunar festivals can differ by a day locally.")
                }
            }
            .themedRows()
        }
        .themedList()
        .navigationTitle("Festivals")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(showAll ? "My region" : "Show all") { showAll.toggle() }
            }
        }
    }
}
