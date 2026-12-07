import AppKit
import WebKit

public enum WebDocumentError: LocalizedError {
    case assetsMissing
    case networkGuardUnavailable

    public var errorDescription: String? {
        switch self {
        case .assetsMissing: return "The app's web assets are missing. Reinstall previewPlus."
        case .networkGuardUnavailable: return "The document was not shown because the network guard could not be set up."
        }
    }
}

/// A web view locked down for showing one untrusted document, plus find bar and zoom. Shared by
/// all web-based renderers; it knows nothing about Markdown.
@MainActor
public final class ViewerWebView: NSView, ViewerActions, NSMenuItemValidation {
    public let webView: WKWebView
    private let findBar = FindBar()

    /// Whether the find bar is showing. Used by pp-check.
    public var isFindBarVisible: Bool { !findBar.isHidden }
    /// Whether the network rule list (R19) is installed. The page loads only after it is. Used by pp-check.
    public private(set) var isNetworkGuarded = false
    private let schemeHandler: ViewerSchemeHandler
    private let entryURL: URL
    private var documentURL: URL
    private var navigationProxy: NavigationProxy?
    private let failureLabel = NSTextField(wrappingLabelWithString: "")
    private var hasRendered = false
    private var recentCrashes: [Date] = []

    /// Called each time the page reports a finished render. Used by the snapshot and benchmark tools.
    public var onRendered: (() -> Void)?

    /// Called with every `viewer:` URL the page loads, such as lazy chunks. Used by pp-check.
    public var onRequest: ((URL) -> Void)? {
        get { schemeHandler.onRequest }
        set { schemeHandler.onRequest = newValue }
    }

    public init(entryPage: String, content: WebDocumentContent) throws {
        guard let assetsRoot = WebAssets.rootURL else { throw WebDocumentError.assetsMissing }
        schemeHandler = ViewerSchemeHandler(assetsRoot: assetsRoot, content: content)
        entryURL = URL(string: "\(ViewerSchemeHandler.scheme)://app/\(entryPage)")!
        documentURL = content.fileURL

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(schemeHandler, forURLScheme: ViewerSchemeHandler.scheme)
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.preferences.isFraudulentWebsiteWarningEnabled = false  // would query a server
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true  // our bundled script only (CSP)
        configuration.suppressesIncrementalRendering = true
        configuration.userContentController.addUserScript(Self.viewOptionsScript())

        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = false
        webView.allowsMagnification = false
        webView.allowsLinkPreview = false  // force-click previews would load links outside our policy
        webView.isHidden = true  // shown once the first render is done, to avoid a white flash
        webView.pageZoom = Self.storedZoom

        super.init(frame: NSRect(x: 0, y: 0, width: 900, height: 1000))

        let proxy = NavigationProxy(owner: self)
        navigationProxy = proxy
        webView.navigationDelegate = proxy
        webView.uiDelegate = proxy
        configuration.userContentController.add(proxy, name: "previewPlus")

        layoutViews()

        // View options are app-wide; every open view follows a change.
        NotificationCenter.default.addObserver(forName: Self.viewOptionsChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyViewOptions() }
        }

        NetworkBlocker.ruleList { [weak self] list in
            guard let self else { return }
            // Fail closed: without the rule list, show nothing rather than risk a network load.
            guard let list else { return self.showFailure(WebDocumentError.networkGuardUnavailable.localizedDescription) }
            self.webView.configuration.userContentController.add(list)
            self.isNetworkGuarded = true
            self.webView.load(URLRequest(url: self.entryURL))
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func layoutViews() {
        wantsLayer = true
        findBar.isHidden = true
        findBar.onSearch = { [weak self] query, backwards in self?.find(query, backwards: backwards) }
        findBar.onClose = { [weak self] in self?.hideFind() }

        failureLabel.alignment = .center
        failureLabel.textColor = .secondaryLabelColor
        failureLabel.isHidden = true
        failureLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(failureLabel)
        NSLayoutConstraint.activate([
            failureLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            failureLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            failureLabel.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -40),
        ])

        let stack = NSStackView(views: [findBar, webView])
        stack.orientation = .vertical
        stack.spacing = 0
        stack.alignment = .leading
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            findBar.widthAnchor.constraint(equalTo: stack.widthAnchor),
            webView.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
    }

    public override var wantsUpdateLayer: Bool { true }

    public override func updateLayer() {
        layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
    }

    /// Re-reads the file, now at `fileURL`, and re-renders it, keeping the scroll position (R6).
    public func reloadDocument(fileURL: URL) {
        documentURL = fileURL
        schemeHandler.content.fileURL = fileURL
        webView.evaluateJavaScript("window.previewPlus && window.previewPlus.reload()")
    }

    private func showFailure(_ message: String) {
        webView.isHidden = true
        failureLabel.stringValue = message
        failureLabel.isHidden = false
    }

    // MARK: - Messages from the page

    fileprivate func handleMessage(_ body: Any) {
        guard let message = body as? [String: Any], let type = message["type"] as? String else { return }
        switch type {
        case "rendered":
            webView.isHidden = false
            if !hasRendered {
                hasRendered = true
                // scripts/check-open.sh times a cold start from `open` to this line.
                ViewerDocumentController.logger.notice("first paint")
                // Give the document keyboard focus so scrolling, Copy, Find and Zoom work at once.
                if let window, window.firstResponder == nil || window.firstResponder === window {
                    window.makeFirstResponder(webView)
                }
            }
            onRendered?()
        // The page's own view controls (top-right overlay).
        case "toggleFullWidth":
            toggle(.fullWidth)
        case "toggleAppearance":
            AppAppearance.toggle()
        case "tocWidth":
            // The page clamps the width; 0 means back to the default.
            let width = (message["width"] as? Double) ?? 0
            if width > 0 { UserDefaults.standard.set(min(max(width, 120), 800), forKey: Self.tocWidthDefaultsKey) }
            else { UserDefaults.standard.removeObject(forKey: Self.tocWidthDefaultsKey) }
            NotificationCenter.default.post(name: Self.viewOptionsChanged, object: nil)
        case "openLink":
            if let href = message["href"] as? String {
                LinkRouter.open(LinkRouter.destination(forHref: href, documentURL: documentURL))
            }
        // Copying from the page (code blocks, heading links, the enlarged picture).
        case "copy":
            if let text = message["text"] as? String { PageClipboard.copyText(text) }
        case "copySvg":
            if let svg = message["svg"] as? String { PageClipboard.copySVG(svg) }
        case "copyImageFile":
            if let src = message["src"] as? String { PageClipboard.copyImageFile(src: src, content: schemeHandler.content) }
        case "copyHeadingLink":
            if let slug = message["slug"] as? String, !slug.isEmpty {
                PageClipboard.copyText(PageClipboard.headingLink(
                    fileURL: documentURL, slug: slug, text: message["text"] as? String ?? slug,
                    markdown: message["markdown"] as? Bool ?? false))
            }
        case "copySnapshot":
            copySnapshot(x: message["x"], y: message["y"], width: message["width"], height: message["height"])
        default:
            break
        }
    }

    /// Copies what the view shows in a rectangle the page names in CSS pixels (the enlarged
    /// diagram). The rectangle is clipped to the view, so the page can only copy what is on screen.
    private func copySnapshot(x: Any?, y: Any?, width: Any?, height: Any?) {
        guard let x = (x as? NSNumber)?.doubleValue, let y = (y as? NSNumber)?.doubleValue,
              let width = (width as? NSNumber)?.doubleValue, let height = (height as? NSNumber)?.doubleValue
        else { return }
        let zoom = webView.pageZoom
        let rect = CGRect(x: x * zoom, y: y * zoom, width: width * zoom, height: height * zoom)
            .intersection(webView.bounds)
        guard !rect.isNull, rect.width >= 1, rect.height >= 1 else { return }
        let configuration = WKSnapshotConfiguration()
        configuration.rect = rect
        configuration.afterScreenUpdates = true
        webView.takeSnapshot(with: configuration) { image, _ in
            MainActor.assumeIsolated {
                if let image { PageClipboard.copyImage(image) }
            }
        }
    }

    fileprivate func allowsNavigation(_ action: WKNavigationAction) -> Bool {
        guard let url = action.request.url else { return false }
        let isEntry = url.scheme == ViewerSchemeHandler.scheme && url.host == "app"
            && url.path == entryURL.path
        return isEntry && action.targetFrame?.isMainFrame == true && action.navigationType != .linkActivated
    }

    fileprivate func route(_ url: URL) {
        LinkRouter.open(LinkRouter.destination(forHref: url.absoluteString, documentURL: documentURL))
    }

    /// Reloads after a WebContent crash, but gives up if the document keeps crashing it.
    fileprivate func contentProcessTerminated() {
        let now = Date()
        recentCrashes = recentCrashes.filter { now.timeIntervalSince($0) < 30 } + [now]
        guard recentCrashes.count <= 2 else {
            return showFailure("This document could not be shown: the web view stopped repeatedly.")
        }
        webView.load(URLRequest(url: entryURL))
    }

    // MARK: - Zoom

    private static let zoomSteps: [CGFloat] = [0.5, 0.67, 0.75, 0.8, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2, 2.5, 3]
    private static let zoomDefaultsKey = "ViewerPageZoom"

    private static var storedZoom: CGFloat {
        let value = UserDefaults.standard.double(forKey: zoomDefaultsKey)
        return value > 0 ? value : 1
    }

    private func setZoom(_ zoom: CGFloat) {
        webView.pageZoom = zoom
        UserDefaults.standard.set(Double(zoom), forKey: Self.zoomDefaultsKey)
    }

    public func viewerZoomIn(_ sender: Any?) {
        if let next = Self.zoomSteps.first(where: { $0 > webView.pageZoom + 0.001 }) { setZoom(next) }
    }

    public func viewerZoomOut(_ sender: Any?) {
        if let next = Self.zoomSteps.last(where: { $0 < webView.pageZoom - 0.001 }) { setZoom(next) }
    }

    public func viewerActualSize(_ sender: Any?) {
        setZoom(1)
    }

    // MARK: - View options (full width, table of contents)

    /// App-wide view settings. Each one sets a class on the page's root element; the page's CSS
    /// and script decide what it means, so the shell stays format-neutral.
    enum ViewOption: CaseIterable {
        case fullWidth, tableOfContents

        var className: String { self == .fullWidth ? "pp-full-width" : "pp-show-toc" }
        var defaultsKey: String { self == .fullWidth ? "ViewerFullWidth" : "ViewerShowTableOfContents" }
        var defaultValue: Bool { self == .tableOfContents }

        var isOn: Bool {
            UserDefaults.standard.object(forKey: defaultsKey) as? Bool ?? defaultValue
        }
    }

    private static let viewOptionsChanged = Notification.Name("PPViewerOptionsChanged")

    /// Width of the table of contents in CSS pixels, set by dragging its edge. Absent = default.
    public static let tocWidthDefaultsKey = "ViewerTableOfContentsWidth"

    private static func viewOptionsJS() -> String {
        let classes = ViewOption.allCases
            .map { "document.documentElement.classList.toggle('\($0.className)', \($0.isOn));" }
            .joined()
        let width = UserDefaults.standard.double(forKey: tocWidthDefaultsKey)
        let style = width > 0
            ? "document.documentElement.style.setProperty('--pp-sidebar-width', '\(Int(width))px');"
            : "document.documentElement.style.removeProperty('--pp-sidebar-width');"
        return classes + style
    }

    /// As a document-start script the classes also hold after WebKit reloads the page, for
    /// example after a content-process crash.
    private static func viewOptionsScript() -> WKUserScript {
        WKUserScript(source: viewOptionsJS(), injectionTime: .atDocumentStart, forMainFrameOnly: true)
    }

    private func toggle(_ option: ViewOption) {
        UserDefaults.standard.set(!option.isOn, forKey: option.defaultsKey)
        NotificationCenter.default.post(name: Self.viewOptionsChanged, object: nil)
    }

    private func applyViewOptions() {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        controller.addUserScript(Self.viewOptionsScript())
        webView.evaluateJavaScript(Self.viewOptionsJS() + "0")
    }

    public func viewerToggleFullWidth(_ sender: Any?) { toggle(.fullWidth) }
    public func viewerToggleTableOfContents(_ sender: Any?) { toggle(.tableOfContents) }

    // MARK: - Find

    public func viewerShowFind(_ sender: Any?) {
        findBar.isHidden = false
        window?.makeFirstResponder(findBar.searchField)
        findBar.searchField.selectText(nil)
    }

    public func viewerFindNext(_ sender: Any?) {
        guard !findBar.query.isEmpty else { return viewerShowFind(sender) }
        find(findBar.query, backwards: false)
    }

    public func viewerFindPrevious(_ sender: Any?) {
        guard !findBar.query.isEmpty else { return viewerShowFind(sender) }
        find(findBar.query, backwards: true)
    }

    private func find(_ query: String, backwards: Bool) {
        guard !query.isEmpty else { return findBar.showResult(found: true) }
        let configuration = WKFindConfiguration()
        configuration.backwards = backwards
        configuration.caseSensitive = false
        configuration.wraps = true
        webView.find(query, configuration: configuration) { [weak self] result in
            self?.findBar.showResult(found: result.matchFound)
        }
    }

    private func hideFind() {
        findBar.isHidden = true
        window?.makeFirstResponder(webView)
    }

    public func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(viewerZoomIn(_:)): return webView.pageZoom < Self.zoomSteps.last! - 0.001
        case #selector(viewerZoomOut(_:)): return webView.pageZoom > Self.zoomSteps.first! + 0.001
        case #selector(viewerActualSize(_:)): return abs(webView.pageZoom - 1) > 0.001
        case #selector(viewerToggleFullWidth(_:)):
            menuItem.state = ViewOption.fullWidth.isOn ? .on : .off
            return true
        case #selector(viewerToggleTableOfContents(_:)):
            menuItem.state = ViewOption.tableOfContents.isOn ? .on : .off
            return true
        default: return true
        }
    }
}

/// Holds the delegate roles weakly, so the web view's configuration does not retain the view.
@MainActor
private final class NavigationProxy: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    weak var owner: ViewerWebView?

    init(owner: ViewerWebView) {
        self.owner = owner
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        guard let owner else { return decisionHandler(.cancel) }
        if owner.allowsNavigation(navigationAction) { return decisionHandler(.allow) }
        decisionHandler(.cancel)
        if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
            owner.route(url)
        }
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
            owner?.route(url)
        }
        return nil
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        owner?.contentProcessTerminated()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame else { return }
        owner?.handleMessage(message.body)
    }
}
