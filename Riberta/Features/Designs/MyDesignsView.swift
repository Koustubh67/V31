import SwiftUI

/// Every design, most recently edited first.
struct MyDesignsView: View {
    @Environment(MerchantSession.self) private var session
    let open: (Design) -> Void

    @State private var renaming: Design?
    @State private var newName = ""
    @State private var deleting: Design?
    @State private var errorMessage: String?

    private let columns = [GridItem(.flexible(), spacing: 14, alignment: .top), GridItem(.flexible(), spacing: 14, alignment: .top)]

    var body: some View {
        NavigationStack {
            Group {
                if session.designs.isEmpty {
                    if session.hasLoaded {
                        EmptyDesignsState()
                    } else {
                        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    ScrollView {
                        if let error = session.loadError {
                            Label(error, systemImage: "wifi.exclamationmark")
                                .font(.footnote)
                                .foregroundStyle(Theme.warning)
                                .padding(.horizontal, Theme.gutter)
                        }
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(session.designs) { design in
                                cell(design)
                            }
                        }
                        .padding(Theme.gutter)
                    }
                    .refreshable { await session.refresh() }
                }
            }
            .background(Theme.background)
            .navigationTitle("My designs")
            // The design is handed to the buttons: dismissing clears `renaming`/`deleting` before
            // a button's action runs, so the actions mustn't read them.
            .alert("Rename design", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
                   presenting: renaming) { design in
                TextField("Name", text: $newName)
                Button("Cancel", role: .cancel) {}
                Button("Save") { Task { await rename(design) } }
            }
            .confirmationDialog("Delete this design?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible, presenting: deleting) { design in
                Button("Delete", role: .destructive) { Task { await delete(design) } }
            } message: { _ in
                Text("It's removed from this iPhone and the cloud. This can't be undone.")
            }
            .errorAlert(message: $errorMessage)
        }
    }

    private func cell(_ design: Design) -> some View {
        Button { open(design) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Color.clear
                    .aspectRatio(0.8, contentMode: .fit)
                    .overlay {
                        FittedDesignThumbnail(design: design)
                            .shadow(color: .black.opacity(0.08), radius: 8, y: 4)
                    }
                Text(design.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text("\(design.format.title) · \(design.updatedAt.dayTitle)")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
        }
        .buttonStyle(PressableButtonStyle())
        .contextMenu {
            Button { open(design) } label: { Label("Open", systemImage: "pencil") }
            Button {
                Task {
                    do { try await session.duplicate(design) } catch { errorMessage = error.userMessage }
                }
            } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
            Button {
                newName = design.name
                renaming = design
            } label: { Label("Rename", systemImage: "character.cursor.ibeam") }
            Button(role: .destructive) { deleting = design } label: { Label("Delete", systemImage: "trash") }
        }
        .accessibilityIdentifier("design-\(design.id)")
    }

    private func rename(_ design: Design) async {
        var design = design
        renaming = nil
        let name = newName.trimmed.clipped(utf16: 120)
        guard !name.isEmpty else { return }
        design.name = name
        do { try await session.saveDesign(design) } catch { errorMessage = error.userMessage }
    }

    private func delete(_ design: Design) async {
        deleting = nil
        do { try await session.deleteDesign(design) } catch { errorMessage = error.userMessage }
    }
}


/// Animated empty state: a poster that keeps being "made" — lines draw in, a pencil moves, sparkles pulse.
private struct EmptyDesignsState: View {
    private let cycle = 4.0

    var body: some View {
        VStack(spacing: 24) {
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let progress = (t.truncatingRemainder(dividingBy: cycle)) / cycle
                illustration(t: t, progress: progress)
            }
            .frame(height: 190)
            VStack(spacing: 6) {
                Text("Creating something?")
                    .font(.system(.title2, design: .rounded).weight(.bold))
                Text("Pick a template in Create.\nEverything you make is saved here.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(Theme.gutter)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("No designs yet. Pick a template in Create. Everything you make is saved here.")
    }

    /// 0…1 ramp of `progress` between `start` and `end`, eased.
    private func ramp(_ progress: Double, _ start: Double, _ end: Double) -> Double {
        let x = min(max((progress - start) / (end - start), 0), 1)
        return x * x * (3 - 2 * x)
    }

    private func illustration(t: Double, progress: Double) -> some View {
        let bob = sin(t * 1.6) * 5
        let line1 = ramp(progress, 0.10, 0.35)
        let line2 = ramp(progress, 0.30, 0.55)
        let badge = ramp(progress, 0.50, 0.70)
        let fade = 1 - ramp(progress, 0.92, 1.0)
        let pencilX = -40 + 80 * (progress < 0.55 ? (progress < 0.35 ? line1 : line2) : 1)
        return ZStack {
            backCard(Color(rgb: 0x1ED760), angle: 10, x: 58, y: 8 - bob * 0.6)
            backCard(Color(rgb: 0xD4AF37), angle: -10, x: -58, y: 8 + bob * 0.6)
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color(rgb: 0x1D5EFF), Color(rgb: 0x3E78FF)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 118, height: 156)
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 10) {
                        Circle().fill(.white.opacity(0.9 * badge))
                            .frame(width: 30, height: 30)
                            .overlay { Image(systemName: "star.fill").font(.caption.bold()).foregroundStyle(Color(rgb: 0xD4AF37)).opacity(badge) }
                            .scaleEffect(0.6 + 0.4 * badge)
                        Capsule().fill(.white.opacity(0.9)).frame(width: 84 * line1, height: 8)
                        Capsule().fill(.white.opacity(0.55)).frame(width: 60 * line2, height: 6)
                        Capsule().fill(.white.opacity(0.55)).frame(width: 70 * line2, height: 6)
                    }
                    .padding(16)
                }
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "pencil.tip")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(8)
                        .background(Color(rgb: 0x081130), in: Circle())
                        .overlay { Circle().strokeBorder(.white.opacity(0.5), lineWidth: 1) }
                        .rotationEffect(.degrees(sin(t * 6) * 8))
                        .offset(x: 14 + pencilX * 0.25, y: 14)
                }
                .opacity(fade)
                .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
                .offset(y: bob - 4)
            sparkle(x: -84, y: -64, phase: t, delay: 0)
            sparkle(x: 86, y: -58, phase: t, delay: 1.1)
            sparkle(x: 70, y: 70, phase: t, delay: 2.2)
        }
    }

    private func backCard(_ color: Color, angle: Double, x: CGFloat, y: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(LinearGradient(colors: [color, color.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 100, height: 134)
            .shadow(color: .black.opacity(0.3), radius: 10, y: 6)
            .rotationEffect(.degrees(angle))
            .offset(x: x, y: y)
    }

    private func sparkle(x: CGFloat, y: CGFloat, phase: Double, delay: Double) -> some View {
        let pulse = (sin(phase * 2.4 + delay * 2) + 1) / 2
        return Image(systemName: "sparkle")
            .font(.system(size: 16 + 8 * pulse, weight: .bold))
            .foregroundStyle(Color(rgb: 0xD4AF37))
            .opacity(0.35 + 0.65 * pulse)
            .offset(x: x, y: y)
    }
}
