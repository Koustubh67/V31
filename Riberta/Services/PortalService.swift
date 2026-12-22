import Foundation
import FirebaseDatabase
import FirebaseRemoteConfig

/// The company page shown after the splash screen, with Continue to go on to the app.
///
/// One switch turns it on, and the database says which page to show:
/// - **Remote Config** `portal` (Boolean, off unless set): the on/off toggle. Its per-country
///   conditions in the console decide by the iPhone's country.
/// - **Realtime Database** `/portal`: the links. They can be changed at any time without an app
///   update, for example to point at another site while the main one is down.
///
///       portal/enabled             optional. false hides the page straight away (a Remote Config
///                                  change can take up to 15 minutes to reach an iPhone)
///       portal/allowExternalHost   optional. true lets links to other sites open in the page;
///                                  otherwise they open in Safari
///       portal/urls/default        the page for every other country
///       portal/urls/IN, US, GB …   the page for one country (two-letter ISO code)
///
/// The shop's country picks the link (before a shop is set up, the iPhone's region), then
/// `default`. Only https links are used. If anything is missing, invalid or slow, the app just
/// opens as usual.
enum PortalService {
    static let toggleKey = "portal"
    static let databasePath = "portal"
    /// How long launch waits for the toggle and links (counted from the start of the splash,
    /// which shows for at least 3 seconds anyway). After that the app opens without the page.
    static let timeLimit: Duration = .seconds(4)

    /// The settings for this launch, or nil when the page is off or couldn't be read in time.
    static func load(backendConfigured: Bool) async -> PortalSettings? {
        #if DEBUG
        // `-RBPortalURL https://…` shows that page without asking Firebase; `-RBPortalURL none`
        // never shows one (any value that isn't an https link).
        if let override = UserDefaults.standard.string(forKey: "RBPortalURL") {
            return PortalSettings(urls: ["DEFAULT": override])
        }
        // The sample shop and the emulator tests never use the live project.
        if UserDefaults.standard.bool(forKey: "RBDemoSeed") || FirebaseBootstrap.databaseEmulator != nil {
            return nil
        }
        #endif
        guard backendConfigured else { return nil }
        return await firstResult(within: timeLimit) {
            guard await isSwitchedOn() else { return nil }
            return await readSettings()
        }
    }

    // MARK: - Remote Config

    private static let remoteConfig: RemoteConfig = {
        let config = RemoteConfig.remoteConfig()
        let settings = RemoteConfigSettings()
        #if DEBUG
        settings.minimumFetchInterval = 0
        #else
        // Turning the page on or off reaches iPhones within about 15 minutes. For an instant
        // stop, set portal/enabled to false in the database.
        settings.minimumFetchInterval = 15 * 60
        #endif
        settings.fetchTimeout = 4
        config.configSettings = settings
        config.setDefaults([toggleKey: false as NSNumber])
        return config
    }()

    private static func isSwitchedOn() async -> Bool {
        let config = remoteConfig
        // Offline or slow: the values fetched on an earlier launch are still active.
        do {
            _ = try await config.fetchAndActivate()
        } catch {
            #if DEBUG
            print("⚠️ Company page: Remote Config fetch failed, using the last values: \(error)")
            #endif
        }
        let value = config.configValue(forKey: toggleKey)
        #if DEBUG
        print("ℹ️ Company page: Remote Config \(toggleKey) = \(value.boolValue) (from \(value.source == .remote ? "the console" : "the app's default"))")
        #endif
        return value.boolValue
    }

    // MARK: - Realtime Database

    private static func readSettings() async -> PortalSettings? {
        do {
            let snapshot = try await Database.database().reference(withPath: databasePath).getData()
            let settings = PortalSettings(databaseValue: snapshot.value)
            #if DEBUG
            print("ℹ️ Company page: /\(databasePath) = \(settings.map { "\($0)" } ?? "nothing there")")
            #endif
            return settings
        } catch {
            #if DEBUG
            print("⚠️ Company page: couldn't read /\(databasePath) (are the rules deployed?): \(error)")
            #endif
            return nil
        }
    }

    // MARK: - Time limit

    /// `operation`'s result, or nil if it takes longer than `limit`. Firebase calls can't be
    /// cancelled, so a slow one finishes in the background and its result is dropped. (A task
    /// group wouldn't do here: it waits for every child task before it returns.)
    static func firstResult<T: Sendable>(
        within limit: Duration,
        _ operation: @escaping @Sendable () async -> T?
    ) async -> T? {
        await withCheckedContinuation { continuation in
            let gate = FirstResult(continuation)
            let timer = Task {
                try? await Task.sleep(for: limit)
                gate.resume(with: nil)
            }
            Task {
                gate.resume(with: await operation())
                timer.cancel()
            }
        }
    }
}

/// The `portal` node of the Realtime Database.
struct PortalSettings: Equatable, Sendable {
    /// false hides the page, whatever Remote Config says.
    var enabled = true
    /// Whether links to other sites open in the page (true) or in Safari (false).
    var allowExternalHost = false
    /// Links by country code, in capitals, plus "DEFAULT".
    var urls: [String: String] = [:]

    init(enabled: Bool = true, allowExternalHost: Bool = false, urls: [String: String] = [:]) {
        self.enabled = enabled
        self.allowExternalHost = allowExternalHost
        self.urls = Dictionary(urls.map { ($0.key.trimmed.uppercased(), $0.value) }, uniquingKeysWith: { first, _ in first })
    }

    /// Reads the node's value from the database. nil if the node isn't there.
    init?(databaseValue: Any?) {
        guard let node = databaseValue as? [String: Any] else { return nil }
        let urls = (node["urls"] as? [String: Any] ?? [:]).compactMapValues { $0 as? String }
        self.init(enabled: Self.bool(node["enabled"]) ?? true,
                  allowExternalHost: Self.bool(node["allowExternalHost"]) ?? false,
                  urls: urls)
    }

    /// The page for a shop in `country`: that country's link if it's a valid https link, otherwise
    /// the default one. nil when the page is off or there's no usable link.
    func route(country: String?) -> PortalRoute? {
        guard enabled else { return nil }
        let code = country?.trimmed.uppercased() ?? ""
        let link = (code.isEmpty ? nil : urls[code]).flatMap(Self.secureURL) ?? urls["DEFAULT"].flatMap(Self.secureURL)
        guard let link, let host = link.host()?.lowercased() else { return nil }
        return PortalRoute(url: link, siteHost: allowExternalHost ? nil : host)
    }

    /// An https link with a host, or nil.
    static func secureURL(_ text: String) -> URL? {
        guard let url = URL(string: text.trimmed),
              url.scheme?.lowercased() == "https",
              let host = url.host(), !host.isEmpty else { return nil }
        return url
    }

    /// The console stores true/false, but a value typed as text ("true") is read too.
    private static func bool(_ value: Any?) -> Bool? {
        if let value = value as? Bool { return value }
        if let text = (value as? String)?.trimmed.lowercased() {
            if text == "true" { return true }
            if text == "false" { return false }
        }
        return nil
    }
}

/// A page to show after the splash, and which links may open inside it.
struct PortalRoute: Equatable, Sendable {
    let url: URL
    /// The site that may open in the page; links to anywhere else open in Safari.
    /// nil lets every https link open in the page.
    let siteHost: String?

    /// Whether `url` may open in the page: an https link on the page's site (the same host or a
    /// subdomain of it, with or without "www.").
    func keepsInPage(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host()?.lowercased(), !host.isEmpty else {
            return false
        }
        guard let siteHost else { return true }
        let site = Self.withoutWWW(siteHost)
        let target = Self.withoutWWW(host)
        return target == site || target.hasSuffix("." + site)
    }

    private static func withoutWWW(_ host: String) -> String {
        host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Schemes handed to iOS even when the page's own script asks (a contact form that opens an
    /// email draft). Each one only opens a draft or asks the person first.
    private static let draftSchemes: Set<String> = ["mailto", "tel", "sms"]

    /// What the page does with a navigation: a tapped link, a redirect, a reload, Back, Home or
    /// the page's own script.
    /// - Parameters:
    ///   - mainFrame: false for a frame inside the page (a video, a map).
    ///   - tapped: the person tapped a link. Redirects, reloads, Back, Home and scripts aren't taps.
    func action(for url: URL, mainFrame: Bool, tapped: Bool) -> PortalLinkAction {
        let scheme = url.scheme?.lowercased() ?? ""
        if ["about", "blob", "data"].contains(scheme) { return .load }
        if scheme == "https" {
            // Frames, the page's own site, and wherever the site sends the page itself (a
            // redirect to another site, a script) load in the page.
            if !mainFrame || !tapped || keepsInPage(url) { return .load }
            // A tapped link to another site (unless the database allows other sites).
            return .openOutside
        }
        guard mainFrame else { return .ignore }
        if Self.draftSchemes.contains(scheme) { return .openOutside }
        // Plain http links and other apps open outside, but only when tapped.
        if tapped, !["javascript", "file"].contains(scheme) { return .openOutside }
        return .ignore
    }
}

/// What the page does with a link or a redirect.
enum PortalLinkAction: Equatable {
    /// Open it in the page.
    case load
    /// Hand it to iOS: Safari, Mail, Phone or another app.
    case openOutside
    /// Do nothing.
    case ignore
}

/// Resumes a continuation once: with the first result, or nil when time runs out.
private final class FirstResult<T>: @unchecked Sendable {
    private var continuation: CheckedContinuation<T?, Never>?
    private let lock = NSLock()

    init(_ continuation: CheckedContinuation<T?, Never>) {
        self.continuation = continuation
    }

    func resume(with value: T?) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: value)
    }
}
