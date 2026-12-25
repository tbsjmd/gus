import AppKit
import GusKit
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
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func menu(for event: NSEvent) -> NSMenu? { nil }
    override func quickLook(with event: NSEvent) {}
    override func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?,
                                 returnType: NSPasteboard.PasteboardType?) -> Any? { nil }
}

/// Phase 1's plain browser: back, reload, an address field and Give it back.
/// A new, memory-only data store for every visit; nothing is written to disk.
@MainActor
final class GuestBrowser: NSObject, WKNavigationDelegate, WKUIDelegate {
    let view: NSView
    private let webView: GuestWebView
    private let address = NSTextField()
    private var recentCrashes: [Date] = []
    /// False if WebKit refused the block list. Nothing loads until this is true.
    private let blockListReady: Task<Bool, Never>

    init(onGiveBack: @escaping () -> Void) {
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

        let back = NSButton(title: "Back", target: nil, action: #selector(WKWebView.goBack(_:)))
        back.target = webView
        let reload = NSButton(title: "Reload", target: nil, action: #selector(WKWebView.reload(_:)))
        reload.target = webView
        let giveBack = ClosureButton(title: "Give it back", action: onGiveBack)
        giveBack.keyEquivalent = ""
        address.placeholderString = "Search or type an address"
        address.setAccessibilityLabel("Search or type an address")
        address.isAutomaticTextCompletionEnabled = false
        let bar = NSStackView(views: [back, reload, address, giveBack])
        bar.orientation = .horizontal
        bar.spacing = 8
        bar.edgeInsets = NSEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
        address.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let stack = NSStackView(views: [bar, webView])
        stack.orientation = .vertical
        stack.spacing = 0
        stack.alignment = .leading
        bar.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        webView.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        view = stack
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        address.target = self
        address.action = #selector(go)
    }

    static let pageGuardScript = """
        (() => {
          for (const name of ['share', 'canShare']) {
            try { delete Navigator.prototype[name]; } catch (e) {}
            try { Object.defineProperty(Navigator.prototype, name, { value: undefined, configurable: false }); } catch (e) {}
          }
          try { Object.defineProperty(window, 'print', { value: function () {}, configurable: false }); } catch (e) {}
        })();
        """

    func focusAddress() {
        view.window?.makeFirstResponder(address)
    }

    func tearDown() {
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.loadHTMLString("", baseURL: nil)
    }

    @objc private func go() {
        guard let url = AddressInput.destination(for: address.stringValue) else { return }
        Task {
            guard await blockListReady.value else { return }
            webView.load(URLRequest(url: url))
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
        } else {
            EscapeLog.write("The page stopped working. Reloaded it.")
            webView.reload()
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let url = webView.url, url.scheme != "about" { address.stringValue = url.absoluteString }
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

final class ClosureButton: NSButton {
    private var handler: (() -> Void)?

    convenience init(title: String, action: @escaping () -> Void) {
        self.init(frame: .zero)
        self.title = title
        bezelStyle = .push
        handler = action
        target = self
        self.action = #selector(fire)
    }

    @objc private func fire() { handler?() }
}
