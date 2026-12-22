import SwiftUI
import UIKit

/// The open business: its brand kit and its designs. Designs are loaded once and then kept up to
/// date locally as the merchant edits, so every screen updates at once.
@MainActor
@Observable
final class MerchantSession {
    let store: any MerchantStore
    let isDemo: Bool

    private(set) var profile: BusinessProfile
    /// Most recently edited first.
    private(set) var designs: [Design] = []
    private(set) var hasLoaded = false
    var loadError: String?

    /// A short confirmation shown at the top of the screen ("Saved to Photos").
    var toast: Toast?

    /// Changes whenever the logo is added, replaced or removed, so previews redraw.
    private(set) var logoRevision = 0

    /// This iPhone's session (account age, last opened, app and iOS version), shown in Settings.
    private(set) var sessionInfo: SessionInfo?
    @ObservationIgnored private var lastSessionWrite: Date?

    init(store: any MerchantStore, profile: BusinessProfile, isDemo: Bool) {
        self.store = store
        self.profile = profile
        self.isDemo = isDemo
    }

    var hasLogo: Bool {
        _ = logoRevision
        return LocalMediaStore.exists(LocalMediaStore.logoId)
    }

    /// Everything a template needs to fill itself in for this business.
    func templateContext(format: DesignFormat, language: String? = nil) -> TemplateContext {
        TemplateContext(format: format, language: language ?? profile.language, brand: profile, hasLogo: hasLogo)
    }

    func design(id: String?) -> Design? {
        guard let id else { return nil }
        return designs.first { $0.id == id }
    }

    // MARK: - Loading

    func loadAll() async {
        do {
            designs = try await store.designs()
            if let profile = try? await store.loadProfile() { self.profile = profile }
            loadError = nil
        } catch {
            loadError = error.userMessage
        }
        hasLoaded = true
    }

    func refresh() async { await loadAll() }

    // MARK: - Brand kit

    func saveProfile(_ updated: BusinessProfile) async throws {
        let profile = updated.sanitized()
        try await store.saveProfile(profile)
        self.profile = profile
    }

    func setLogo(_ image: UIImage?) throws {
        if let image {
            try LocalMediaStore.save(image, id: LocalMediaStore.logoId, maxDimension: 800)
        } else {
            LocalMediaStore.delete(LocalMediaStore.logoId)
        }
        logoRevision += 1
    }

    // MARK: - Designs

    /// Saves a new or edited design and returns what was stored.
    @discardableResult
    func saveDesign(_ design: Design) async throws -> Design {
        var design = design.sanitized()
        if let existing = self.design(id: design.id) { design.createdAt = existing.createdAt }
        // Update the list first, so the screen never waits for the network.
        designs.removeAll { $0.id == design.id }
        designs.insert(design, at: 0)
        try await store.saveDesign(design)
        return design
    }

    func deleteDesign(_ design: Design) async throws {
        try await store.deleteDesign(id: design.id)
        designs.removeAll { $0.id == design.id }
        removeUnusedPhotos(of: design)
    }

    /// A copy saved alongside the original.
    @discardableResult
    func duplicate(_ design: Design) async throws -> Design {
        var copy = design
        copy.id = UUID().uuidString
        copy.name = "\(design.name) copy".clipped(utf16: 120)
        copy.createdAt = .now
        copy.layers = copy.layers.map { layer in
            var layer = layer
            layer.id = UUID().uuidString
            return layer
        }
        return try await saveDesign(copy)
    }

    /// Photos live only on this iPhone. Once no design uses one, it's deleted.
    private func removeUnusedPhotos(of design: Design) {
        let stillUsed = designs.reduce(into: Set<String>()) { $0.formUnion($1.imageIds) }
        for id in design.imageIds where id != LocalMediaStore.logoId && !stillUsed.contains(id) {
            LocalMediaStore.delete(id)
        }
    }

    // MARK: - Session

    /// Saves this iPhone's session details to `users/{uid}/session` when the app opens or
    /// comes back to the foreground (at most every 10 minutes). Fire-and-forget: offline, it's
    /// queued and synced later.
    func recordSessionOpened(now: Date = .now) {
        if let last = lastSessionWrite, now.timeIntervalSince(last) < 600 { return }
        lastSessionWrite = now
        guard !isDemo else {
            sessionInfo = SessionInfo.current(signedInAt: now, now: now)
            return
        }
        let info = SessionInfo.current(signedInAt: Account.createdAt, now: now)
        sessionInfo = info
        Task { try? await store.saveSession(info) }
    }

    // MARK: - Feedback

    func showToast(_ title: String, symbol: String = "checkmark.circle.fill") {
        toast = Toast(title: title, symbol: symbol)
    }
}

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let symbol: String
}
