import SwiftUI
import WebKit

/// The company page after the splash screen, full screen (see `PortalService`).
///
/// - Whatever the site answers is shown: pages (2xx), redirects followed to wherever they lead
///   (3xx), and the site's own error pages (4xx, 5xx). Back, Forward, Home and Refresh get the
///   person out of an error page, and Continue is always there.
/// - Only when the first page gets no answer at all (no connection, the site can't be reached)
///   does the app carry on by itself, so there's never an empty screen.
struct PortalView: View {
    let route: PortalRoute
    /// Called once, when the first page has finished loading (the splash can go).
    var loaded: () -> Void = {}
    let finish: () -> Void

    @State private var page = PortalPage()

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                // Edge to edge at the top: the site's own background goes behind the status bar,
                // while its content starts below it.
                PortalWebView(route: route, page: page, loaded: loaded, couldNotLoad: finish)
                    .ignoresSafeArea(edges: .top)
                if !page.hasLoaded {
                    // Covers the empty web view until the site answers (no white flash).
                    ZStack {
                        Theme.background
                        ProgressView()
                            .controlSize(.large)
                            .accessibilityLabel("Loading")
                    }
                    .ignoresSafeArea(edges: .top)
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.25), value: page.hasLoaded)
            bottomBar
        }
        .background(Theme.background.ignoresSafeArea())
        // Light or dark to match the site, so the status bar stays readable over its colours.
        .preferredColorScheme(page.colorScheme)
        .animation(.easeInOut(duration: 0.2), value: page.colorScheme)
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            barButton("chevron.backward", label: "Back", id: "portal-back", enabled: page.canGoBack) {
                page.webView?.goBack()
            }
            Spacer(minLength: 12)
            barButton("chevron.forward", label: "Forward", id: "portal-forward", enabled: page.canGoForward) {
                page.webView?.goForward()
            }
            Spacer(minLength: 12)
            barButton("house", label: "Home", id: "portal-home", enabled: true) {
                page.webView?.load(URLRequest(url: route.url))
            }
            Spacer(minLength: 12)
            if page.isLoading && page.hasLoaded {
                ProgressView()
                    .frame(width: 48, height: 48)
                    .padding(.horizontal, 6)
                    .accessibilityLabel("Loading")
            } else {
                barButton("arrow.clockwise", label: "Refresh", id: "portal-reload", enabled: page.hasLoaded) {
                    page.webView?.reload()
                }
            }
        //    Spacer(minLength: 12)
        //    Button(action: finish) {
        //        HStack(spacing: 8) {
        //            Text("Continue")
        //            Image(systemName: "arrow.right")
        //        }
        //        .font(.headline)
        //        .lineLimit(1)
        //        .foregroundStyle(.white)
        //        .padding(.horizontal, 26)
        //        .frame(minHeight: 50)
        //        .background(Theme.brandFill, in: Capsule())
        //    }
        //    .accessibilityIdentifier("portal-continue")
        }
        .padding(.horizontal, max(Theme.gutter, 16))
        .padding(.vertical, 12)
        .background(.bar)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.hairline).frame(height: 0.5)
        }
    }

    private func barButton(_ symbol: String, label: String, id: String, enabled: Bool,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 48, height: 48)
                .padding(.horizontal, 6)
                .contentShape(Rectangle())
        }
        .tint(Theme.brand)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

/// What the page is doing, for the buttons. The web view fills it in.
@MainActor
@Observable
final class PortalPage {
    var canGoBack = false
    var canGoForward = false
    var isLoading = true
    /// The site has answered (a page, or its error page). Until then, getting no answer at all
    /// closes the page; after it, the page stays.
    var hasLoaded = false
    /// Light or dark, to match the site's background (nil until the site answers).
    var colorScheme: ColorScheme?
    @ObservationIgnored weak var webView: WKWebView?

    /// Looks at what's actually drawn behind the status bar (the reported page colour isn't
    /// reliable: it's often plain white even on a dark page), then picks light or dark so the
    /// status bar's text stays readable on it.
    func matchColorScheme(of webView: WKWebView) {
        let strip = max(webView.safeAreaInsets.top, 20)
        let configuration = WKSnapshotConfiguration()
        configuration.rect = CGRect(x: 0, y: 0, width: webView.bounds.width, height: strip)
        configuration.afterScreenUpdates = true
        configuration.snapshotWidth = 40
        webView.takeSnapshot(with: configuration) { [weak self] image, _ in
            guard let self, let color = image.flatMap(Self.averageColor) else { return }
            self.colorScheme = color.relativeLuminance > 0.45 ? .light : .dark
            #if DEBUG
            print("ℹ️ Company page: behind the status bar \(color.hexString) → \(self.colorScheme == .light ? "light" : "dark")")
            #endif
        }
    }

    /// The image's average colour (drawn into a single pixel).
    private static func averageColor(of image: UIImage) -> UIColor? {
        guard let cgImage = image.cgImage, let sRGB = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        let drawn = pixel.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                                          bytesPerRow: 4, space: sRGB,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard drawn, pixel[3] > 128 else { return nil }   // nothing drawn there yet
        return UIColor(red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255, blue: CGFloat(pixel[2]) / 255, alpha: 1)
    }
}

private struct PortalWebView: UIViewRepresentable {
    let route: PortalRoute
    let page: PortalPage
    let loaded: () -> Void
    let couldNotLoad: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(route: route, page: page, loaded: loaded, couldNotLoad: couldNotLoad)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        // Nothing the site stores (cookies, local storage) is kept after the page closes.
        configuration.websiteDataStore = .nonPersistent()
        configuration.allowsInlineMediaPlayback = true

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        #if DEBUG
        webView.isInspectable = true
        #endif
        context.coordinator.observe(webView)
        page.webView = webView
        webView.load(URLRequest(url: route.url, timeoutInterval: 15))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        private let route: PortalRoute
        private let page: PortalPage
        private let loaded: () -> Void
        private let couldNotLoad: () -> Void
        private var observations: [NSKeyValueObservation] = []
        private var gaveUp = false
        private var reportedLoaded = false

        init(route: PortalRoute, page: PortalPage, loaded: @escaping () -> Void, couldNotLoad: @escaping () -> Void) {
            self.route = route
            self.page = page
            self.loaded = loaded
            self.couldNotLoad = couldNotLoad
        }

        func observe(_ webView: WKWebView) {
            let page = page
            observations = [
                webView.observe(\.canGoBack, options: [.initial, .new]) { webView, _ in
                    MainActor.assumeIsolated { page.canGoBack = webView.canGoBack }
                },
                webView.observe(\.canGoForward, options: [.initial, .new]) { webView, _ in
                    MainActor.assumeIsolated { page.canGoForward = webView.canGoForward }
                },
                webView.observe(\.isLoading, options: [.initial, .new]) { webView, _ in
                    MainActor.assumeIsolated { page.isLoading = webView.isLoading }
                },
            ]
        }

        // MARK: Where links go

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = action.request.url else { return .cancel }
            // `targetFrame` is nil for a link that opens a new window; that's treated like the page.
            let mainFrame = action.targetFrame?.isMainFrame ?? true
            switch route.action(for: url, mainFrame: mainFrame, tapped: action.navigationType == .linkActivated) {
            case .load:
                return .allow
            case .openOutside:
                await UIApplication.shared.open(url)
                return .cancel
            case .ignore:
                return .cancel
            }
        }

        /// A link that opens a new window (target="_blank") opens here instead. It has already
        /// been through the check above.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            webView.load(action.request)
            return nil
        }

        // MARK: Loading

        // Every answer from the site is shown, including its error pages (404, 503…): there's no
        // check on the status code. Redirects are followed by the check above.

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            page.hasLoaded = true
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // Only once the page has drawn: before that its background reads as plain white.
            page.matchColorScheme(of: webView)
            if !reportedLoaded {
                reportedLoaded = true
                loaded()
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            failed(error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            failed(error)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            webView.reload()
        }

        private func failed(_ error: Error) {
            let error = error as NSError
            // Replaced by another load (a quick second tap): not a failure.
            if error.domain == NSURLErrorDomain, error.code == NSURLErrorCancelled { return }
            // No answer at all for the first page (no connection, the site can't be reached):
            // go on to the app. Once something is showing, it stays, and Refresh can try again.
            if !page.hasLoaded { giveUp() }
        }

        private func giveUp() {
            guard !gaveUp else { return }
            gaveUp = true
            couldNotLoad()
        }
    }
}

#Preview {
    PortalView(route: PortalRoute(url: URL(string: "https://rib-erta-web-dev.site/privacy-gdpr/")!, siteHost: "rib-erta-web-dev.site")) {}
}