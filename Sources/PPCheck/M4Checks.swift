// Checks for milestone M4 (docs/intend.md §9): R9 and R18 to R21 in the real web view, with the
// hostile test files in corpus/hostile/. Each defence is probed on its own: the renderer (what the
// document can produce), the content security policy (script injected past the renderer), the
// network rule list (a page without the policy), the resource handler and the navigation policy.
import AppKit
import Network
import PreviewPlusCore
import WebKit

/// A TCP listener on 127.0.0.1 that counts connections. Any request the web view makes to it is
/// a network request R19 forbids.
@MainActor
final class Canary {
    private let listener: NWListener
    private(set) var requests: [String] = []
    var port: UInt16 { listener.port?.rawValue ?? 0 }
    var base: String { "http://127.0.0.1:\(port)" }

    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
    }

    func start() async -> Bool {
        listener.newConnectionHandler = { [weak self] connection in
            connection.start(queue: .main)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { data, _, _, _ in
                let line = data.flatMap { String(data: $0, encoding: .utf8) }?
                    .components(separatedBy: "\r\n").first ?? "(no request line)"
                MainActor.assumeIsolated { self?.requests.append(line) }
                connection.cancel()
            }
        }
        listener.start(queue: .main)
        let end = Date().addingTimeInterval(5)
        while port == 0 && Date() < end { try? await Task.sleep(for: .milliseconds(20)) }
        return port != 0
    }

    func stop() { listener.cancel() }
}

extension Checks {
    func m4Checks() async throws {
        try await highlightChecks()
        try await hostileChecks()
        try await ruleListChecks()
    }

    /// Opens a file from disk in a view and window like `open(_:)` does.
    func openFile(_ file: URL) throws -> Fixture {
        let view = try MarkdownRenderer().makeView(for: file) as! ViewerWebView
        var count = 0
        view.onRendered = { count += 1 }
        let window = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: 900, height: 700),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = view
        window.orderBack(nil)
        return Fixture(window: window, view: view, renders: { count })
    }

    /// Waits until the page has finished work after its first paint, such as colouring code.
    func waitUntilSettled(_ view: ViewerWebView) async -> Bool {
        for _ in 0..<150 {
            if await js(view, "document.documentElement.dataset.ppPending ?? ''") == "" { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return false
    }

    static let corpus = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("corpus")

    // MARK: R9

    func highlightChecks() async throws {
        print("M4: syntax highlighting (R9)")
        var served: [URL] = []
        let f = try openFile(Self.corpus.appendingPathComponent("code.md"))
        f.view.onRequest = { served.append($0) }
        f.window.appearance = NSAppearance(named: .aqua)
        _ = await wait(until: { f.renders() >= 1 })
        expect(await waitUntilSettled(f.view), "the code is coloured soon after the first paint")
        let languages = await js(f.view, """
            [...document.querySelectorAll('pre > code[class^="language-"]')]
              .filter((code) => code.querySelector('[class^="hljs-"]'))
              .map((code) => code.className.slice(9)).join(' ')
            """)
        let coloured = Set(languages.split(separator: " ").map(String.init))
        expect(coloured.count >= 18, "code in at least 18 languages is coloured (\(coloured.sorted().joined(separator: ", ")))")
        let plain = await js(f.view, """
            [...document.querySelectorAll('pre > code')].filter((code) => !code.querySelector('[class^="hljs-"]'))
              .map((code) => code.className || 'none').join(' ')
            """)
        expect(plain == "none language-klingon none", "unlabelled, unknown and indented code stays plain (\(plain))")

        let keyword = "getComputedStyle(document.querySelector('.language-swift .hljs-keyword')).color"
        let light = await js(f.view, keyword)
        f.window.appearance = NSAppearance(named: .darkAqua)
        var dark = light
        for _ in 0..<50 where dark == light {
            try? await Task.sleep(for: .milliseconds(100))
            dark = await js(f.view, keyword)
        }
        expect(light == "rgb(196, 42, 122)" && dark == "rgb(250, 153, 205)",
               "code colours come from the theme and follow light and dark (\(light) → \(dark))")
        // A reload, as live reload does, colours before the swap: the languages are loaded, so the
        // code never shows plain for a moment.
        f.view.reloadDocument(fileURL: Self.corpus.appendingPathComponent("code.md"))
        _ = await wait(until: { f.renders() >= 2 })
        let afterReload = await js(f.view, "[document.documentElement.dataset.ppPending ?? 'none', document.querySelectorAll('.language-swift .hljs-keyword').length > 0].join(' ')")
        expect(afterReload == "none true", "a reload shows the code coloured at once (\(afterReload))")

        // esbuild names a chunk after its entry module: highlight-*.js, bash-*.js and so on.
        let chunks = served.map(\.lastPathComponent).filter { served in served.hasSuffix(".js") && !served.hasPrefix("viewer") }
        let languageChunks = chunks.filter { name in coloured.contains { name.hasPrefix("\($0)-") } || name.hasPrefix("javascript-") }
        expect(chunks.contains { $0.hasPrefix("highlight-") } && languageChunks.count >= 12,
               "highlight.js and each language load as their own chunks (\(languageChunks.count) language chunks)")
        f.window.orderOut(nil)

        // The page's first request arrives on a later turn of the run loop, so the hook, set right
        // after the view is made, sees every load.
        var plainServed: [URL] = []
        let none = try open("# No code\n\nJust text and `inline code`.\n\n    indented, so no label\n")
        none.view.onRequest = { plainServed.append($0) }
        _ = await wait(until: { none.renders() >= 1 })
        let fetched = plainServed.contains { $0.host == "document" }
        let highlighting = plainServed.filter { $0.lastPathComponent.hasPrefix("highlight-") }
        expect(fetched && highlighting.isEmpty, "a document without labelled code does not load highlight.js")
        none.window.orderOut(nil)
    }

    // MARK: R18 to R21

    /// Copies corpus/hostile to a temporary folder, with an image outside it and a symlink to it.
    func hostileFolder() throws -> URL {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("pp-check-hostile-\(UUID().uuidString)")
        let folder = base.appendingPathComponent("hostile")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: Self.corpus.appendingPathComponent("hostile"), to: folder)
        try FileManager.default.copyItem(at: folder.appendingPathComponent("inside.png"),
                                         to: base.appendingPathComponent("outside.png"))
        try FileManager.default.createSymbolicLink(atPath: folder.appendingPathComponent("link-outside.png").path,
                                                   withDestinationPath: "../outside.png")
        return folder
    }

    func hostileChecks() async throws {
        print("M4: hostile documents stay inert (R18 to R21)")
        let canary = try Canary()
        guard await canary.start() else { return expect(false, "the canary listener starts") }
        defer { canary.stop() }
        var destinations: [LinkRouter.Destination] = []
        let originalOpener = LinkRouter.opener
        LinkRouter.opener = { destinations.append($0) }
        defer { LinkRouter.opener = originalOpener }

        let folder = try hostileFolder()
        let f = try openFile(folder.appendingPathComponent("hostile.md"))
        _ = await wait(until: { f.renders() >= 1 })
        var drawn = 0
        for _ in 0..<100 where drawn < 2 {
            drawn = Int(await js(f.view, "document.querySelectorAll('.pp-mermaid > svg').length")) ?? 0
            if drawn < 2 { try? await Task.sleep(for: .milliseconds(100)) }
        }
        // Drawn, not refused: the payloads in labels, links and styles must reach Mermaid's SVG.
        let errors = await js(f.view, "[...document.querySelectorAll('.pp-mermaid-error')].map((e) => e.textContent).join(' | ')")
        expect(drawn == 2, "both hostile Mermaid blocks were drawn (\(drawn); \(errors))")
        let label = await js(f.view, "document.querySelector('.pp-mermaid svg')?.textContent ?? ''")
        expect(label.contains("label") && label.contains("link"), "the hostile labels are in the diagram, as text (\(label.prefix(80)))")
        expect(await waitUntilSettled(f.view), "the hostile page's code was coloured")
        try? await Task.sleep(for: .milliseconds(500))

        expect(f.view.isNetworkGuarded, "the document view installed the network rule list before loading")

        // R18: what the document produced.
        expect(await js(f.view, "typeof window.ppPwned") == "undefined", "no payload in the document ran")
        let scan = await js(f.view, #"""
            JSON.stringify([...document.body.querySelectorAll('*')].flatMap((el) => {
              const bad = [];
              // The app's own controls (the overlay and the contents sidebar) may have buttons.
              const appUI = el.closest('.pp-view-controls, .pp-toc');
              if (/^(script|iframe|frame|object|embed|form|meta|base|link|input|button|textarea|style)$/i.test(el.localName)
                  && !el.closest('svg') && !(appUI && el.localName === 'button')) bad.push(el.localName);
              if (el.localName === 'script') bad.push('script in svg');
              for (const a of el.attributes) {
                const value = a.value.replace(/[\u0000- ]/g, '');
                if (/^on/i.test(a.name) || /^(srcdoc|formaction)$/i.test(a.name)) bad.push(`${el.localName}[${a.name}]`);
                if (/(^|:)(href|src|action|data)$/i.test(a.name) && /^(javascript|vbscript|data:text|file):/i.test(value)) {
                  bad.push(`${el.localName}[${a.name}=${a.value}]`);
                }
              }
              return bad;
            }))
            """#)
        expect(scan == "[]", "the page holds no script, handler, frame, form or unsafe URL, Mermaid's SVG included (\(scan))")
        expect(await js(f.view, "document.scripts.length") == "1", "the only script element is the app's own")
        let bridge = await js(f.view, "typeof window.webkit?.messageHandlers?.previewPlus?.postMessage")
        let reload = await js(f.view, "typeof window.previewPlus?.reload")
        expect(bridge == "function" && reload == "function",
               "headings named webkit and previewPlus do not clobber the page's globals (\(bridge), \(reload))")

        // R19, R20: images the document asked for, loaded eagerly so lazy loading cannot hide a
        // result. Mermaid keeps an <img> from a hostile label (its handler stripped, as the scan
        // above shows); the policy blocks its load, so only the document's own images count here.
        let images = await js(f.view, #"""
            (async () => {
              const results = await Promise.all([...document.querySelectorAll('.markdown-body img:not(.pp-mermaid img)')].map((img) =>
                new Promise((resolve) => {
                  const probe = new Image();
                  probe.onload = () => resolve(`${img.getAttribute('src').split('/').pop()}=loaded`);
                  probe.onerror = () => resolve(`${img.getAttribute('src').split('/').pop()}=refused`);
                  probe.src = img.getAttribute('src');
                })));
              return results.sort().join(' ');
            })()
            """#, async: true)
        expect(images == "evil.svg=loaded inside.png=loaded link-outside.png=refused notes.txt=refused",
               "only images inside the folder load; a symlink out and a non-image do not (\(images))")
        let probes = await js(f.view, #"""
            (async () => {
              const urls = ['viewer://resource/%2e%2e/outside.png', 'viewer://resource/..%2Foutside.png',
                            'viewer://resource/../outside.png', 'viewer://resource//etc/hosts',
                            'viewer://document', 'viewer://app/markdown/viewer.js'];
              const results = await Promise.all(urls.map((src) => new Promise((resolve) => {
                const probe = new Image();
                probe.onload = () => resolve(`loaded ${src}`);
                probe.onerror = () => resolve('refused');
                probe.src = src;
              })));
              return results.filter((r) => r !== 'refused').join(', ') || 'all refused';
            })()
            """#, async: true)
        expect(probes == "all refused", "crafted resource URLs cannot reach outside the folder (\(probes))")
        expect(await js(f.view, "typeof window.ppPwned") == "undefined", "the SVG's script did not run")

        // R18, R19: script injected past the renderer, as a bug in it would allow. The policy
        // must block inline script, handlers, data: script and eval.
        let csp = await js(f.view, #"""
            (() => {
              const div = document.createElement('div');
              div.innerHTML = '<img src="x" onerror="window.ppPwned=\'inline handler\'">'
                + '<svg><animate onbegin="window.ppPwned=\'svg handler\'" attributeName="x" dur="1s"/></svg>';
              document.body.append(div);
              const inline = document.createElement('script');
              inline.textContent = "window.ppPwned = 'inline script'";
              document.body.append(inline);
              const data = document.createElement('script');
              data.src = "data:text/javascript,window.ppPwned='data script'";
              document.body.append(data);
              const results = [];
              try { eval('1'); results.push('eval ran'); } catch { results.push('eval blocked'); }
              try { new Function('return 1')(); results.push('Function ran'); } catch { results.push('Function blocked'); }
              return results.join(', ');
            })()
            """#)
        try? await Task.sleep(for: .milliseconds(800))
        let pwned = await js(f.view, "String(window.ppPwned)")
        expect(pwned == "undefined", "the policy blocks injected inline script, handlers and data: script (\(pwned))")
        expect(csp == "eval blocked, Function blocked", "the policy blocks eval and new Function (\(csp))")

        // R19: every way a page can reach the network, with the policy and the rule list in place.
        let c = canary.base
        _ = await js(f.view, """
            (() => {
              fetch('\(c)/fetch').catch(() => {});
              new Image().src = '\(c)/image';
              try { navigator.sendBeacon('\(c)/beacon', 'x'); } catch {}
              try { new WebSocket('ws://127.0.0.1:\(canary.port)/socket'); } catch {}
              try { new EventSource('\(c)/events'); } catch {}
              try { const x = new XMLHttpRequest(); x.open('GET', '\(c)/xhr'); x.send(); } catch {}
              document.body.style.backgroundImage = 'url(\(c)/css-background)';
              const style = document.createElement('style');
              style.textContent = '@import url(\(c)/css-import); @font-face { font-family: x; src: url(\(c)/font); } body { font-family: x; }';
              document.head.append(style);
              for (const rel of ['prefetch', 'preload', 'stylesheet', 'icon']) {
                const link = document.createElement('link');
                link.rel = rel; link.as = 'image'; link.href = '\(c)/link-' + rel;
                document.head.append(link);
              }
              const frame = document.createElement('iframe');
              frame.src = '\(c)/iframe';
              document.body.append(frame);
              return 0;
            })()
            """)

        // R21: navigation is cancelled. A link click goes to the shell, never into the view;
        // other navigation is dropped. The second link stops the page's click handler, so the
        // navigation policy has to catch it.
        _ = await js(f.view, """
            (() => {
              window.open('\(c)/window-open');
              const a = document.createElement('a');
              a.href = '\(c)/clicked';
              document.body.append(a);
              a.click();
              const b = document.createElement('a');
              b.href = '\(c)/past-the-handler';
              b.addEventListener('click', (event) => event.stopPropagation());
              document.body.append(b);
              b.click();
              const form = document.createElement('form');
              form.action = '\(c)/form'; form.method = 'post';
              document.body.append(form);
              try { form.submit(); } catch {}
              return 0;
            })()
            """)
        try? await Task.sleep(for: .milliseconds(300))
        _ = await js(f.view, "location.href = '\(c)/location'; 0")
        try? await Task.sleep(for: .milliseconds(300))
        _ = await js(f.view, "location.href = 'viewer://document'; 0")
        try? await Task.sleep(for: .milliseconds(1500))

        expect(canary.requests.isEmpty, "the page made no network request (\(canary.requests))")
        let location = await js(f.view, "location.href")
        expect(location == "viewer://app/markdown/index.html", "the view never navigated away (\(location))")
        let text = await pageText(f.view)
        expect(text.contains("Hostile document"), "the document is still shown")
        let routed = destinations.compactMap { destination -> String? in
            if case .external(let url) = destination { return url.path }
            return nil
        }
        expect(routed == ["/clicked", "/past-the-handler"],
               "link clicks go to the shell for the browser, even past the page's handler; window.open, forms and location do not (\(routed))")

        // R12, R21: where each link of the document goes when clicked.
        destinations = []
        _ = await js(f.view, """
            (() => {
              for (const a of document.querySelectorAll('.markdown-body a[href]:not([href^="#"])')) a.click();
              return 0;
            })()
            """)
        _ = await wait(until: { destinations.count >= 8 }, timeout: 3)
        let unsafe = destinations.filter { destination in
            if case .external(let url) = destination { return !["http", "https", "mailto"].contains(url.scheme ?? "") }
            return false
        }
        expect(unsafe.isEmpty, "no link opens anything but a web page or mail (\(unsafe))")
        func goes(_ check: (LinkRouter.Destination) -> Bool) -> Bool { destinations.contains(where: check) }
        expect(goes { if case .reveal(let url) = $0 { return url.lastPathComponent == "evil.command" }; return false },
               "a link to a program reveals it in Finder instead of running it")
        expect(goes { if case .document(let url) = $0 { return url.lastPathComponent == "other.md" }; return false },
               "a link to another Markdown file opens it in the app")
        expect(goes { $0 == .external(URL(string: "https://example.com/")!) }, "a web link opens in the browser")
        expect(canary.requests.isEmpty, "still no network request after clicking every link")
        f.window.orderOut(nil)
    }

    /// R19: the rule list on its own, on a page without the content security policy. A control
    /// view without the rule list must reach the canary, or the check would prove nothing.
    func ruleListChecks() async throws {
        print("M4: the network rule list blocks requests on its own (R19)")
        let canary = try Canary()
        guard await canary.start() else { return expect(false, "the canary listener starts") }
        defer { canary.stop() }
        var list: WKContentRuleList?
        var answered = false
        NetworkBlocker.ruleList { list = $0; answered = true }
        _ = await wait(until: { answered })
        guard let list else { return expect(false, "the rule list compiles") }

        let page = """
            <p>probe</p><img src="\(canary.base)/img">
            <script>fetch('\(canary.base)/fetch').catch(() => {});</script>
            """
        func load(blocked: Bool) async -> Int {
            let before = canary.requests.count
            let configuration = WKWebViewConfiguration()
            configuration.websiteDataStore = .nonPersistent()
            if blocked { configuration.userContentController.add(list) }
            let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 200, height: 200), configuration: configuration)
            let delegate = LoadWaiter()
            view.navigationDelegate = delegate
            view.loadHTMLString(page, baseURL: nil)
            _ = await wait(until: { delegate.finished }, timeout: 5)
            try? await Task.sleep(for: .milliseconds(1200))
            return canary.requests.count - before
        }
        let control = await load(blocked: false)
        expect(control > 0, "control: a view without the rule list reaches the canary (\(control) requests)")
        let blocked = await load(blocked: true)
        expect(blocked == 0, "with the rule list, a page without the policy makes no request (\(blocked) requests)")
    }

    func js(_ view: ViewerWebView, _ script: String, async: Bool) async -> String {
        var value: String?
        view.webView.callAsyncJavaScript("return await \(script)", arguments: [:], in: nil, in: .page) { result in
            switch result {
            case .success(let v): value = "\(v)"
            case .failure(let error): value = "error: \(error)"
            }
        }
        _ = await wait(until: { value != nil })
        return value ?? ""
    }
}

@MainActor
private final class LoadWaiter: NSObject, WKNavigationDelegate {
    var finished = false
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finished = true }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { finished = true }
}
