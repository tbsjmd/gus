import AppKit
import GusKit
import SwiftUI
import WebKit

/// The web view with the parts that could reach the owner's Mac taken out.
final class GuestWebView: WKWebView {
    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        let items = menu.items
        let entries = items.map {
            MenuEntry(identifier: $0.identifier?.rawValue, action: $0.action.map(NSStringFromSelector),
                      isSeparator: $0.isSeparatorItem)
        }
        let keep = MenuAllowlist.keptIndices(entries)
        menu.removeAllItems()
        keep.forEach { menu.addItem(items[$0]) }
        super.willOpenMenu(menu, with: event)
    }

    /// Look Up (force click or three-finger tap) can open Dictionary or other apps.
    override func quickLook(with event: NSEvent) {}

    /// Services (and their keyboard shortcuts) hand the selection to other apps.
    override func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?,
                                 returnType: NSPasteboard.PasteboardType?) -> Any? { nil }
}

/// The text editor macOS uses inside the address field, without its menu, Services, Look Up,
/// Writing Tools or AutoFill suggestions (which can show the owner's contacts).
final class GuardedFieldEditor: NSTextView {
    /// Builds the text system, then calls init(frame:textContainer:) below.
    override init(frame: NSRect) {
        super.init(frame: frame)
    }

    override init(frame: NSRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        isFieldEditor = true
        writingToolsBehavior = .none
        isAutomaticTextCompletionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isContinuousSpellCheckingEnabled = false
        insertionPointColor = NSColor(Color.gusMocha)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func menu(for event: NSEvent) -> NSMenu? { nil }
    override func quickLook(with event: NSEvent) {}
    override func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?,
                                 returnType: NSPasteboard.PasteboardType?) -> Any? { nil }
}

/// The rounded corners round the page.
private final class PageView: NSView {
    init(_ web: NSView) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.backgroundColor = .white
        web.autoresizingMask = [.width, .height]
        addSubview(web)
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}

/// The guest's browser: a page, an address field, back, and reload. VisitScreen lays them out.
/// A new, memory-only data store for every visit; nothing is written to disk.
@MainActor
final class GuestBrowser: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    let page: NSView
    let address = NSTextField()
    /// True while the guest is on "Where to?", with no page open.
    @Published private(set) var isHome = true
    @Published private(set) var canGoBack = false
    @Published private(set) var isLoading = false
    @Published private(set) var progress = 0.0
    /// Why a page didn't open, for a few seconds.
    @Published private(set) var note: String?
    private var clearNote: Task<Void, Never>?
    private let webView: GuestWebView
    private var recentCrashes: [Date] = []
    /// False if WebKit refused the block list. Nothing loads until this is true.
    private let blockListReady: Task<Bool, Never>

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.writingToolsBehavior = .none
        config.preferences.isElementFullscreenEnabled = false
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.allowsAirPlayForMediaPlayback = false
        // Runs before any page script, in every frame. The Share sheet (AirDrop, Mail, Messages) and the
        // print panel are system windows outside Gus, and WebKit has no public switch for either.
        config.userContentController.addUserScript(WKUserScript(
            source: GuestBrowser.pageGuardScript, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        let content = config.userContentController
        blockListReady = Task { @MainActor in
            do {
                guard let list = try await WKContentRuleListStore.default().compileContentRuleList(
                    forIdentifier: "local-addresses", encodedContentRuleList: LocalAddress.contentRules)
                else { return false }
                content.add(list)
                return true
            } catch {
                EscapeLog.write("The browser won't load pages: WebKit refused the block list (\(error.localizedDescription)).")
                return false
            }
        }
        webView = GuestWebView(frame: .zero, configuration: config)
        webView.allowsLinkPreview = false
        webView.allowsMagnification = true

        address.setAccessibilityLabel("Search or type an address")
        address.isAutomaticTextCompletionEnabled = false
        address.isBordered = false
        address.drawsBackground = false
        address.focusRingType = .none
        address.font = Brand.nsFont(19)
        address.textColor = NSColor(Color.gusMocha)
        address.usesSingleLineMode = true
        address.cell?.isScrollable = true
        page = PageView(webView)
        super.init()
        webView.publisher(for: \.canGoBack).assign(to: &$canGoBack)
        webView.publisher(for: \.isLoading).assign(to: &$isLoading)
        webView.publisher(for: \.estimatedProgress).assign(to: &$progress)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        address.target = self
        address.action = #selector(go)
        // Starts the page's own process now, not in the middle of the first animation.
        webView.loadHTMLString("", baseURL: nil)
    }

    private static let notAPage = "Gus doesn’t open downloads or links to other apps."

    static let pageGuardScript = """
        (() => {
          for (const name of ['share', 'canShare']) {
            try { delete Navigator.prototype[name]; } catch (e) {}
            try { Object.defineProperty(Navigator.prototype, name, { value: undefined, configurable: false }); } catch (e) {}
          }
          try { Object.defineProperty(window, 'print', { value: function () {}, configurable: false }); } catch (e) {}
        })();
        """

    /// Puts the guest's typing where they'd expect it.
    func focus() {
        address.window?.makeFirstResponder(isHome ? address : webView)
    }

    /// While Gus is asking for the owner, nothing they type may reach the page.
    func letGo() {
        page.window?.makeFirstResponder(nil)
    }

    func back() { webView.goBack() }
    func reloadOrStop() {
        if isLoading { webView.stopLoading() } else { webView.reload() }
    }

    func tearDown() {
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.loadHTMLString("", baseURL: nil)
    }

    @objc func go() {
        guard let url = AddressInput.destination(for: address.stringValue) else { return }
        note = nil
        isHome = false
        focus()
        Task {
            guard await blockListReady.value else { return didNotOpen("The browser can’t open pages right now.") }
            webView.load(URLRequest(url: url))
        }
    }

    /// Says why, and goes back to "Where to?" if there's no earlier page to stay on.
    private func didNotOpen(_ why: String) {
        note = why
        if webView.backForwardList.currentItem == nil {
            isHome = true
            focus()
        }
        clearNote?.cancel()
        clearNote = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { self?.note = nil }
        }
    }

    // MARK: Navigation

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async
        -> WKNavigationActionPolicy {
        let decision = URLPolicy.decide(url: navigationAction.request.url,
                                        shouldPerformDownload: navigationAction.shouldPerformDownload)
        if decision == .cancel {
            let scheme = navigationAction.request.url?.scheme ?? "none"
            EscapeLog.write("Blocked a link or download in the browser (kind: \(scheme)\(navigationAction.shouldPerformDownload ? ", download" : "")).")
            // WebKit doesn't report these as failures. Frames inside a page are blocked quietly.
            if navigationAction.targetFrame?.isMainFrame != false {
                let isAddress = URLPolicy.allowedSchemes.contains(scheme) && !navigationAction.shouldPerformDownload
                didNotOpen(isAddress ? "Gus doesn’t open that address." : Self.notAPage)
            }
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async
        -> WKNavigationResponsePolicy {
        guard navigationResponse.canShowMIMEType else {
            EscapeLog.write("Blocked a download in the browser.")
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.cancel { _ in }
        EscapeLog.write("Cancelled a download in the browser.")
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.cancel { _ in }
        EscapeLog.write("Cancelled a download in the browser.")
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        let now = Date()
        recentCrashes = recentCrashes.filter { now.timeIntervalSince($0) < 10 } + [now]
        if recentCrashes.count > 2 {
            EscapeLog.write("The page kept stopping. Showed a blank page instead.")
            webView.loadHTMLString("", baseURL: nil)
            didNotOpen("That page kept stopping, so Gus closed it.")
        } else {
            EscapeLog.write("The page stopped working. Reloaded it.")
            webView.reload()
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Not while the guest is typing the next one.
        if let url = webView.url, url.scheme != "about", address.currentEditor() == nil { address.stringValue = url.absoluteString }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        let e = error as NSError
        if e.domain == NSURLErrorDomain, e.code == NSURLErrorCancelled {  // stopped, or another page was asked for first
            if !webView.isLoading, webView.backForwardList.currentItem == nil { isHome = true; focus() }
        } else if e.domain == "WebKitErrorDomain" {
            didNotOpen(Self.notAPage)
        } else {
            didNotOpen("That page didn’t open. Check the address or the Wi-Fi, then try again.")
        }
    }

    // MARK: UI

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        // No new windows: a link that wants one opens here instead, if it's allowed at all.
        if URLPolicy.decide(url: navigationAction.request.url, shouldPerformDownload: false) == .allow {
            webView.load(navigationAction.request)
        }
        return nil
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo) async -> [URL]? {
        EscapeLog.write("Blocked a file upload in the browser.")
        return nil
    }

    func webView(_ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
                 initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision {
        EscapeLog.write("Denied a camera or microphone request in the browser.")
        return .deny
    }
}
