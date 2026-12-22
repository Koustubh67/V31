import SwiftUI

/// The navy gradient with soft glows used behind the splash, intro and setup screens.
struct HeroBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: Theme.heroColors, startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(Color(rgb: 0x1D5EFF).opacity(0.45)).frame(width: 320).blur(radius: 90).offset(x: 160, y: -260)
            Circle().fill(Color(rgb: 0x1ED760).opacity(0.18)).frame(width: 280).blur(radius: 90).offset(x: -170, y: 260)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Splash

/// Shown while the app starts: signing in, loading the business and its designs.
///
/// The logo is drawn exactly where the system launch screen draws it (project.yml →
/// `UILaunchScreen`: the `SplashLogo` image, centred on the screen) and at the same size, so the
/// app opens straight into this screen without a jump. While loading, a light sweeps around the
/// logo's edge and the logo gently breathes; the name fades in underneath.
struct SplashView: View {
    /// The logo's size in points. `SplashLogo` in the asset catalog is made at this size.
    static let logoSize: CGFloat = 120
    /// The corner radius of an iOS app icon at `logoSize` (baked into `SplashLogo`).
    static let logoRadius: CGFloat = logoSize * 0.2237

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var breathing = false

    var body: some View {
        ZStack {
            HeroBackground()
            logo
                .overlay(alignment: .top) {
                    titles
                        .fixedSize()
                        // Below the logo, without moving the logo off the screen's centre.
                        .alignmentGuide(.top) { _ in -(Self.logoSize + 40) }
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 8)
                }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Riberta is loading")
        .accessibilityIdentifier("splash")
        .onAppear {
            withAnimation(.easeOut(duration: 0.5)) { appeared = true }
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { breathing = true }
        }
    }

    private var logo: some View {
        Image("SplashLogo")
            .resizable()
            .interpolation(.high)
            .frame(width: Self.logoSize, height: Self.logoSize)
            .background {
                // A soft glow in the logo's colours.
                RoundedRectangle(cornerRadius: Self.logoRadius)
                    .fill(Color(rgb: 0x5B3FD6).opacity(0.55))
                    .blur(radius: 30)
                    .opacity(appeared ? 1 : 0)
            }
            .overlay {
                LoadingSweep(cornerRadius: Self.logoRadius)
                    .padding(-10)
                    .opacity(appeared ? 1 : 0)
            }
            .scaleEffect(breathing ? 1.04 : 1)
    }

    private var titles: some View {
        VStack(spacing: 6) {
            Text("Riberta")
                .font(.system(size: 34, weight: .bold, design: .rounded))
            Text("Posters and posts for your shop")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.75))
        }
        .foregroundStyle(.white)
    }
}

/// The loading indicator around the splash logo: a bright light that runs around a rounded
/// outline, once every 1.4 seconds.
private struct LoadingSweep: View {
    /// The logo's corner radius; the outline keeps the same curve a little further out.
    let cornerRadius: CGFloat
    private let outset: CGFloat = 10
    private let period: Double = 1.4

    var body: some View {
        TimelineView(.animation) { context in
            let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
            let outline = RoundedRectangle(cornerRadius: cornerRadius + outset)
            ZStack {
                outline.strokeBorder(.white.opacity(0.12), lineWidth: 2.5)
                outline.strokeBorder(
                    AngularGradient(
                        gradient: Gradient(stops: [
                            .init(color: .white.opacity(0), location: 0),
                            .init(color: .white.opacity(0), location: 0.55),
                            .init(color: .white.opacity(0.55), location: 0.88),
                            .init(color: .white, location: 1),
                        ]),
                        center: .center,
                        angle: .degrees(turn * 360)
                    ),
                    lineWidth: 2.5
                )
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Intro

/// Three screens on first launch that show what the app does, before the one-screen setup.
struct IntroPager: View {
    let finish: () -> Void
    @State private var page = 0
    /// How far the pages are being dragged sideways.
    @State private var drag: CGFloat = 0

    private let pages: [IntroPage] = [
        IntroPage(title: "Ready-made designs for your shop",
                  text: "Sales, new arrivals, menus, openings and 200+ festival designs, already filled in with your shop's name.",
                  visual: .templates),
        IntroPage(title: "Festivals from around the world",
                  text: "Christmas, Lunar New Year, Eid, Diwali, Thanksgiving and more, with your country's festivals first.",
                  visual: .languages),
        IntroPage(title: "Edit anything. Share anywhere.",
                  text: "Change words, colours and photos like on Canva. Then share to WhatsApp and Instagram, or print a poster.",
                  visual: .editing),
    ]

    private var isLast: Bool { page == pages.count - 1 }

    var body: some View {
        ZStack {
            HeroBackground()
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button("Skip") { finish() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .opacity(isLast ? 0 : 1)
                        .disabled(isLast)
                        .accessibilityIdentifier("intro-skip")
                }
                .padding(.horizontal, 12)

                // A simple pager rather than a paged TabView: all three pages are built up front,
                // so Next always moves exactly one page (a paged TabView could bounce back when a
                // page's content appeared mid-slide).
                GeometryReader { proxy in
                    let width = proxy.size.width
                    HStack(spacing: 0) {
                        ForEach(pages.indices, id: \.self) { index in
                            IntroPageView(page: pages[index])
                                .frame(width: width)
                                .accessibilityHidden(index != page)
                        }
                    }
                    .offset(x: -CGFloat(page) * width + drag)
                    .contentShape(Rectangle())
                    .gesture(swipe(width: width))
                }
                .clipped()

                HStack(spacing: 8) {
                    ForEach(pages.indices, id: \.self) { index in
                        Capsule()
                            .fill(.white.opacity(index == page ? 1 : 0.35))
                            .frame(width: index == page ? 22 : 8, height: 8)
                    }
                }
                .animation(.snappy, value: page)
                .padding(.bottom, 22)
                .accessibilityElement()
                .accessibilityLabel("Page \(page + 1) of \(pages.count)")
                .accessibilityIdentifier("intro-page")

                Button {
                    if isLast {
                        finish()
                    } else {
                        withAnimation(.snappy) { page += 1 }
                    }
                } label: {
                    Label(isLast ? "Get started" : "Next", systemImage: "arrow.right")
                        .labelStyle(TrailingIconLabelStyle())
                        .font(.headline)
                        .foregroundStyle(Theme.heroColors[1])
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(PressableButtonStyle())
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
                .accessibilityIdentifier("intro-next")
            }
        }
        .preferredColorScheme(.dark)
    }

    /// Swipe left or right to change page; the edges resist.
    private func swipe(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                let dx = value.translation.width
                let atEdge = (page == 0 && dx > 0) || (page == pages.count - 1 && dx < 0)
                drag = atEdge ? dx / 3 : dx
            }
            .onEnded { value in
                let swipe = value.predictedEndTranslation.width
                var target = page
                if swipe < -width * 0.25 { target += 1 }
                if swipe > width * 0.25 { target -= 1 }
                withAnimation(.snappy) {
                    page = min(max(target, 0), pages.count - 1)
                    drag = 0
                }
            }
    }
}

private struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.title
            configuration.icon
        }
    }
}

private struct IntroPage {
    enum Visual { case templates, languages, editing }
    let title: String
    let text: String
    let visual: Visual
}

private struct IntroPageView: View {
    let page: IntroPage

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                visual(size: min(proxy.size.width - 48, proxy.size.height * 0.58))
                    .frame(height: proxy.size.height * 0.6)
                VStack(spacing: 12) {
                    Text(page.title)
                        .font(.system(size: 28, weight: .bold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(page.text)
                        .font(.body)
                        .foregroundStyle(.white.opacity(0.78))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 28)
                Spacer(minLength: 12)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    @ViewBuilder
    private func visual(size: CGFloat) -> some View {
        switch page.visual {
        case .templates: TemplatesVisual(size: size)
        case .languages: LanguagesVisual(size: size)
        case .editing: EditingVisual(size: size)
        }
    }
}

// MARK: - Intro visuals (real templates, rendered live)

private enum IntroSamples {
    static let brand = BusinessProfile(name: "Your Shop", phone: "555 0123", address: "Main Street",
                                       brandColor: "#E11D48", country: "US", language: "en")

    static func design(_ template: DesignTemplate, _ format: DesignFormat, language: String = "en") -> Design {
        var brand = brand
        brand.language = language
        return template.makeDesign(TemplateContext(format: format, language: language, brand: brand))
    }

    static func festival(_ id: String, language: String) -> Design {
        let festival = Festivals.festival(id)!
        return design(TemplateLibrary.templates(for: festival)[0], .square, language: language)
    }
}

private struct Card: View {
    let design: Design
    let width: CGFloat

    var body: some View {
        DesignThumbnail(design: design, width: width, cornerRadius: width * 0.06)
            .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
    }
}

/// Three everyday templates, fanned out.
private struct TemplatesVisual: View {
    let size: CGFloat
    @State private var designs: [Design] = []

    var body: some View {
        ZStack {
            if designs.count == 3 {
                Card(design: designs[0], width: size * 0.46)
                    .rotationEffect(.degrees(-11))
                    .offset(x: -size * 0.27, y: size * 0.05)
                Card(design: designs[2], width: size * 0.46)
                    .rotationEffect(.degrees(11))
                    .offset(x: size * 0.27, y: size * 0.05)
                Card(design: designs[1], width: size * 0.54)
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            guard designs.isEmpty else { return }
            designs = [IntroSamples.design(TemplateLibrary.newArrivalsArch, .portrait),
                       IntroSamples.design(TemplateLibrary.megaSale, .portrait),
                       IntroSamples.design(TemplateLibrary.grandOpening, .portrait)]
        }
        .accessibilityHidden(true)
    }
}

/// Festival designs from four parts of the world, each labelled with its country.
private struct LanguagesVisual: View {
    let size: CGFloat
    @State private var designs: [(String, Design)] = []

    var body: some View {
        let cell = size * 0.44
        LazyVGrid(columns: [GridItem(.fixed(cell), spacing: size * 0.05), GridItem(.fixed(cell))], spacing: size * 0.05) {
            ForEach(designs.indices, id: \.self) { index in
                Card(design: designs[index].1, width: cell)
                    .overlay(alignment: .bottomLeading) {
                        Text(designs[index].0)
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                            .foregroundStyle(Theme.heroColors[1])
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.white, in: Capsule())
                            .offset(x: -6, y: 10)
                    }
                    .rotationEffect(.degrees(index.isMultiple(of: 2) ? -3 : 3))
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            guard designs.isEmpty else { return }
            designs = [("🇺🇸 United States", IntroSamples.festival("christmas", language: "en")),
                       ("🇸🇬 Singapore", IntroSamples.festival("chineseNewYear", language: "en")),
                       ("🇦🇪 UAE", IntroSamples.festival("eidAlFitr", language: "ar")),
                       ("🇮🇳 India", IntroSamples.festival("diwali", language: "hi"))]
        }
        .accessibilityHidden(true)
    }
}

/// A design being edited: the headline selected, the tools below, and Share.
private struct EditingVisual: View {
    let size: CGFloat
    @State private var design: Design?

    var body: some View {
        let width = size * 0.68
        ZStack {
            if let design {
                let scale = width / design.canvasSize.width
                Card(design: design, width: width)
                    .overlay(alignment: .topLeading) {
                        if let headline = headline(of: design) {
                            let frame = headline.frame
                            SelectionMark()
                                .frame(width: frame.width * scale + 12, height: frame.height * scale + 12)
                                .offset(x: frame.minX * scale - 6, y: frame.minY * scale - 6)
                        }
                    }
                HStack(spacing: 18) {
                    ForEach(["textformat", "photo", "square.on.circle", "paintpalette"], id: \.self) { symbol in
                        Image(systemName: symbol)
                    }
                }
                .font(.headline)
                .foregroundStyle(Theme.heroColors[1])
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(.white, in: Capsule())
                .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
                .offset(y: width / 2 + 8)
                Label("Share", systemImage: "square.and.arrow.up")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Color(rgb: 0x1ED760), in: Capsule())
                    .shadow(color: .black.opacity(0.25), radius: 10, y: 5)
                    .offset(x: width / 2 - 10, y: -width / 2 - 4)
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            guard design == nil else { return }
            design = IntroSamples.design(TemplateLibrary.bigSaleStripe, .square)
        }
        .accessibilityHidden(true)
    }

    /// The biggest text on the design.
    private func headline(of design: Design) -> DesignLayer? {
        design.layers.filter { $0.kind == .text && $0.rotation == 0 }.max { ($0.fontSize ?? 0) < ($1.fontSize ?? 0) }
    }
}

/// A selection outline with corner handles, like the editor's.
private struct SelectionMark: View {
    var body: some View {
        Rectangle()
            .strokeBorder(Theme.selection, lineWidth: 2)
            .overlay {
                GeometryReader { proxy in
                    ForEach(0..<4, id: \.self) { corner in
                        Circle()
                            .fill(.white)
                            .overlay(Circle().strokeBorder(Theme.selection, lineWidth: 2))
                            .frame(width: 12, height: 12)
                            .position(x: corner % 2 == 0 ? 0 : proxy.size.width, y: corner < 2 ? 0 : proxy.size.height)
                    }
                }
            }
    }
}
