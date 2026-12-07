// End-to-end checks against a real web view, run by scripts/test.sh. Usage:
//
//   pp-check --web-root <dir>
//
// Prints one line per check and exits non-zero if any fails.
import AppKit
import PreviewPlusCore
import WebKit

@MainActor
final class Checks {
    var failures = 0

    func expect(_ condition: Bool, _ message: String) {
        print(condition ? "  ok   \(message)" : "  FAIL \(message)")
        if !condition { failures += 1 }
    }

    func wait(until condition: () -> Bool, timeout: TimeInterval = 15) async -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while !condition() && Date() < end {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    func tempFile(_ name: String, _ text: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pp-check-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent(name)
        try Data(text.utf8).write(to: file)
        return file
    }

    struct Fixture {
        let window: NSWindow
        let view: ViewerWebView
        let renders: () -> Int
    }

    func open(_ text: String) throws -> Fixture {
        let file = try tempFile("doc.md", text)
        let view = try MarkdownRenderer().makeView(for: file) as! ViewerWebView
        var count = 0
        view.onRendered = { count += 1 }
        let window = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: 800, height: 600),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = view
        window.orderBack(nil)
        return Fixture(window: window, view: view, renders: { count })
    }

    func pageText(_ view: ViewerWebView) async -> String {
        var text: String?
        view.webView.evaluateJavaScript("document.body.innerText") { result, _ in text = result as? String ?? "" }
        _ = await wait(until: { text != nil })
        return text ?? ""
    }

    func js(_ view: ViewerWebView, _ script: String) async -> String {
        var value: String?
        view.webView.evaluateJavaScript(script) { result, error in
            value = result.map { "\($0)" } ?? "error: \(String(describing: error))"
        }
        _ = await wait(until: { value != nil })
        return value ?? ""
    }

    func markdownChecks() async throws {
        print("markdown: anchors, raw HTML and appearance")
        let filler = String(repeating: "Filler paragraph.\n\n", count: 80)
        let f = try open("# Top\n\n[jump](#11-far-away) <b>not bold</b>\n\n\(filler)## 11. Far away\n\n\(filler)end\n")
        f.window.appearance = NSAppearance(named: .aqua)
        _ = await wait(until: { f.renders() >= 1 })

        _ = await js(f.view, "document.querySelector('a[href=\"#11-far-away\"]').click(); 0")
        try? await Task.sleep(for: .milliseconds(100))
        let top = Double(await js(f.view, "document.getElementById('11-far-away').getBoundingClientRect().top")) ?? -1
        let scrolled = Double(await js(f.view, "scrollY")) ?? 0
        expect(scrolled > 0 && top >= 0 && top < 40, "in-document link scrolls to its heading (top \(Int(top)) px)")
        expect(await js(f.view, "location.href").hasSuffix("/markdown/index.html"), "the page did not navigate")
        let boldCount = await js(f.view, "document.querySelectorAll('.markdown-body b').length")
        let text = await pageText(f.view)
        expect(boldCount == "0" && text.contains("<b>not bold</b>"), "raw HTML shows as text")

        let light = await js(f.view, "getComputedStyle(document.body).backgroundColor")
        f.window.appearance = NSAppearance(named: .darkAqua)
        var dark = light
        for _ in 0..<50 where dark == light {
            try? await Task.sleep(for: .milliseconds(100))
            dark = await js(f.view, "getComputedStyle(document.body).backgroundColor")
        }
        expect(light == "rgb(255, 255, 255)" && dark == "rgb(30, 30, 30)", "switches light to dark live (\(light) → \(dark))")
        f.window.orderOut(nil)
    }

    func viewControlChecks() async throws {
        print("markdown: view controls overlay")
        UserDefaults.standard.removeObject(forKey: "ViewerFullWidth")
        AppAppearance.set(.light)
        let f = try open("# Controls\n\ntext\n")
        _ = await wait(until: { f.renders() >= 1 })
        let place = await js(f.view, """
            (() => { const b = document.querySelector('.pp-view-controls'), r = b.getBoundingClientRect();
              return innerWidth - r.right < 30 && r.top < 30 && getComputedStyle(b).position === 'fixed'; })()
            """)
        expect(place == "1" || place == "true", "the view controls sit in the top-right corner")

        _ = await js(f.view, "document.querySelector('.pp-control-width').click(); 0")
        try? await Task.sleep(for: .milliseconds(200))
        let pressed = await js(f.view, "document.querySelector('.pp-control-width').getAttribute('aria-pressed')")
        let full = await js(f.view, "document.documentElement.classList.contains('pp-full-width')")
        expect(pressed == "true" && (full == "1" || full == "true") && UserDefaults.standard.bool(forKey: "ViewerFullWidth"),
               "the full-width button turns Use Full Width on")

        let light = await js(f.view, "getComputedStyle(document.body).backgroundColor")
        _ = await js(f.view, "document.querySelector('.pp-control-theme').click(); 0")
        var dark = light
        for _ in 0..<50 where dark == light {
            try? await Task.sleep(for: .milliseconds(100))
            dark = await js(f.view, "getComputedStyle(document.body).backgroundColor")
        }
        let title = await js(f.view, "document.querySelector('.pp-control-theme').title")
        expect(light == "rgb(255, 255, 255)" && dark == "rgb(30, 30, 30)" && AppAppearance.current == .dark
               && title == "Switch to Light Mode", "the theme button switches the app to dark (\(light) → \(dark), \(title))")

        AppAppearance.set(.system)
        UserDefaults.standard.removeObject(forKey: "ViewerFullWidth")
        f.window.orderOut(nil)
    }

    func diagramChecks() async throws {
        print("markdown: Mermaid diagrams")
        let f = try open("# Diagram\n\n```mermaid\nflowchart LR\n  A[Start] --> B[End]\n```\n\n```mermaid\nflowchart LR\n  A -->\n```\n")
        f.window.appearance = NSAppearance(named: .aqua)
        _ = await wait(until: { f.renders() >= 1 })
        let drawn = await js(f.view, "document.querySelectorAll('.pp-mermaid > svg').length")
        let labels = await js(f.view, "document.querySelector('.pp-mermaid > svg')?.textContent ?? ''")
        expect(drawn == "1" && labels.contains("Start") && labels.contains("End"), "a Mermaid block draws as a diagram (\(drawn) drawn)")
        let error = await js(f.view, "document.querySelector('.pp-mermaid-error')?.textContent ?? ''")
        let source = await js(f.view, "document.querySelector('.pp-mermaid-source')?.textContent ?? ''")
        expect(error.contains("Parse error") && source.contains("A -->"), "a broken diagram shows its error and keeps its source")
        expect(await js(f.view, "document.querySelectorAll('body > svg, body > div[id^=\"dpp-mermaid\"]').length") == "0",
               "Mermaid leaves no scratch elements behind")

        let fill = "document.querySelector('.pp-mermaid > svg .node rect, .pp-mermaid > svg .node polygon') && getComputedStyle(document.querySelector('.pp-mermaid > svg .node rect, .pp-mermaid > svg .node polygon')).fill"
        let light = await js(f.view, fill)
        f.window.appearance = NSAppearance(named: .darkAqua)
        var dark = light
        for _ in 0..<50 where dark == light {
            try? await Task.sleep(for: .milliseconds(100))
            dark = await js(f.view, fill)
        }
        expect(light == "rgb(255, 255, 255)" && dark == "rgb(38, 38, 38)", "diagram colours (--pp-diagram-fill) follow light and dark live (\(light) → \(dark))")
        f.window.orderOut(nil)
    }

    func viewOptionChecks() async throws {
        print("markdown: table of contents, full width, wide tables")
        for key in ["ViewerFullWidth", "ViewerShowTableOfContents", "ViewerTableOfContentsWidth"] { UserDefaults.standard.removeObject(forKey: key) }
        let filler = String(repeating: "Filler paragraph.\n\n", count: 40)
        let wide = "| " + (1...14).map { "column \($0)" }.joined(separator: " | ") + " |\n|"
            + String(repeating: "---|", count: 14) + "\n| " + (1...14).map { "value-\($0)-xxxxxxxx" }.joined(separator: " | ") + " |\n"
        let doc = "# Title\n\n## Alpha\n\n\(wide)\n\(filler)### Alpha one\n\n\(filler)## Beta\n\n\(filler)### Beta one\n\n\(filler)"
        let f = try open(doc)
        f.window.setContentSize(NSSize(width: 1600, height: 700))
        _ = await wait(until: { f.renders() >= 1 })

        let shown = await js(f.view, "getComputedStyle(document.querySelector('nav.pp-toc')).display")
        let entries = await js(f.view, "document.querySelectorAll('nav.pp-toc a').length")
        expect(shown == "block" && entries == "4", "table of contents shows by default (\(entries) entries)")

        _ = await js(f.view, "document.querySelector('nav.pp-toc button[data-id=\"alpha\"]').click(); 0")
        let folded = await js(f.view, "getComputedStyle(document.querySelector('nav.pp-toc a[href=\"#alpha-one\"]')).display === 'none' || document.querySelector('nav.pp-toc a[href=\"#alpha-one\"]').offsetParent === null")
        expect(folded == "1" || folded == "true", "a section folds")

        _ = await js(f.view, "document.querySelector('nav.pp-toc a[href=\"#beta\"]').click(); 0")
        try? await Task.sleep(for: .milliseconds(150))
        let top = Double(await js(f.view, "document.getElementById('beta').getBoundingClientRect().top")) ?? -1
        expect(top >= 0 && top < 40, "a contents entry scrolls to its heading (top \(Int(top)) px)")
        // The highlight follows scrolling on the next animation frame, which WebKit pauses while
        // the page is hidden, for example while the screen is locked.
        var current = ""
        for _ in 0..<20 where current != "#beta" {
            try? await Task.sleep(for: .milliseconds(100))
            current = await js(f.view, "document.querySelector('nav.pp-toc a[aria-current]')?.getAttribute('href') ?? ''")
        }
        let visibility = await js(f.view, "document.visibilityState")
        if current != "#beta" && visibility == "hidden" {
            print("  skip the current section is highlighted: the page is hidden (screen locked?), so animation frames are paused")
        } else {
            expect(current == "#beta", "the current section is highlighted ('\(current)')")
        }

        UserDefaults.standard.removeObject(forKey: ViewerWebView.tocWidthDefaultsKey)
        _ = await js(f.view, """
            (() => { const h = document.querySelector('.pp-toc-resizer');
              const e = (type, x) => h.dispatchEvent(new PointerEvent(type, { clientX: x, button: 0, pointerId: 1, bubbles: true }));
              e('pointerdown', 270); e('pointermove', 340); e('pointermove', 400); e('pointerup', 400); return 0; })()
            """)
        try? await Task.sleep(for: .milliseconds(200))
        let navWidth = Double(await js(f.view, "document.querySelector('nav.pp-toc').getBoundingClientRect().width")) ?? 0
        let stored = UserDefaults.standard.double(forKey: ViewerWebView.tocWidthDefaultsKey)
        expect(navWidth == 400 && stored == 400, "dragging the sidebar edge resizes it and remembers the width (\(Int(navWidth)) px, stored \(Int(stored)))")
        _ = await js(f.view, "document.querySelector('.pp-toc-resizer').dispatchEvent(new MouseEvent('dblclick', { bubbles: true })); 0")
        try? await Task.sleep(for: .milliseconds(200))
        let reset = Double(await js(f.view, "document.querySelector('nav.pp-toc').getBoundingClientRect().width")) ?? 0
        expect(reset == 270 && UserDefaults.standard.object(forKey: ViewerWebView.tocWidthDefaultsKey) == nil,
               "double-clicking the edge restores the default width (\(Int(reset)) px)")

        let tableFits = await js(f.view, """
            (() => { const w = document.querySelector('.table-wrap'), b = document.querySelector('.markdown-body');
              const s = getComputedStyle(b); const right = b.getBoundingClientRect().right - parseFloat(s.paddingRight);
              return w.getBoundingClientRect().right <= right + 1 && w.scrollWidth > w.clientWidth; })()
            """)
        expect(tableFits == "1" || tableFits == "true", "a wide table stays in the column and scrolls")

        let narrow = Double(await js(f.view, "document.querySelector('.markdown-body').getBoundingClientRect().width")) ?? 0
        f.window.makeFirstResponder(f.view.webView)
        _ = f.window.firstResponder?.tryToPerform(#selector(ViewerActions.viewerToggleFullWidth(_:)), with: nil)
        try? await Task.sleep(for: .milliseconds(200))
        let full = Double(await js(f.view, "document.querySelector('.markdown-body').getBoundingClientRect().width")) ?? 0
        expect(narrow <= 1060 && full > 1250, "Use Full Width widens the column (\(Int(narrow)) → \(Int(full)) px)")

        _ = f.window.firstResponder?.tryToPerform(#selector(ViewerActions.viewerToggleTableOfContents(_:)), with: nil)
        try? await Task.sleep(for: .milliseconds(200))
        expect(await js(f.view, "getComputedStyle(document.querySelector('nav.pp-toc')).display") == "none",
               "Show Table of Contents hides it again")
        for key in ["ViewerFullWidth", "ViewerShowTableOfContents", "ViewerTableOfContentsWidth"] { UserDefaults.standard.removeObject(forKey: key) }
        f.window.orderOut(nil)
    }

    func run() async {
        do {
            print("render, focus and menu actions")
            let f = try open("# Title\n\nfind me")
            expect(await wait(until: { f.renders() >= 1 }), "page reports a render")
            expect(!f.view.webView.isHidden, "web view is visible after render")
            expect(f.window.firstResponder === f.view.webView, "web view has keyboard focus after first render")
            let responder = f.window.firstResponder
            expect(responder?.tryToPerform(#selector(ViewerActions.viewerShowFind(_:)), with: nil) == true,
                   "Find reaches the view through the responder chain")
            expect(f.view.isFindBarVisible, "find bar shows")
            f.window.makeFirstResponder(f.view.webView)
            _ = f.window.firstResponder?.tryToPerform(#selector(ViewerActions.viewerActualSize(_:)), with: nil)
            expect(f.view.webView.pageZoom == 1, "Actual Size sets zoom to 1")
            _ = f.window.firstResponder?.tryToPerform(#selector(ViewerActions.viewerZoomIn(_:)), with: nil)
            expect(f.view.webView.pageZoom > 1, "Zoom In enlarges")
            f.view.viewerActualSize(nil)
            f.window.orderOut(nil)

            try await markdownChecks()
            try await viewOptionChecks()
            try await diagramChecks()
            try await viewControlChecks()
            try await m2Checks()
            try await m4Checks()
            try await readingToolsChecks()

            print("reload follows a moved file")
            let m = try open("first")
            _ = await wait(until: { m.renders() >= 1 })
            let moved = try tempFile("moved.md", "second version")
            m.view.reloadDocument(fileURL: moved)
            expect(await wait(until: { m.renders() >= 2 }), "reload reports a render")
            expect(await pageText(m.view).contains("second version"), "page shows the moved file's text")
            m.window.orderOut(nil)

            print("a failed reload recovers")
            let r = try open("good")
            _ = await wait(until: { r.renders() >= 1 })
            r.view.reloadDocument(fileURL: URL(fileURLWithPath: "/nonexistent/x.md"))
            _ = await wait(until: { r.renders() >= 2 })
            expect(await pageText(r.view).contains("could not be read"), "missing file shows an error")
            let back = try tempFile("back.md", "recovered")
            r.view.reloadDocument(fileURL: back)
            _ = await wait(until: { r.renders() >= 3 })
            let text = await pageText(r.view)
            expect(text.contains("recovered") && !text.contains("could not be read"),
                   "next good reload replaces the error")
            r.window.orderOut(nil)

            print("a second document window opens next to the first")
            let docA = try ViewerDocument(contentsOf: try tempFile("a.md", "A"), ofType: "net.daringfireball.markdown")
            let docB = try ViewerDocument(contentsOf: try tempFile("b.md", "B"), ofType: "net.daringfireball.markdown")
            NSDocumentController.shared.addDocument(docA)
            docA.makeWindowControllers()
            let windowA = docA.windowControllers.first!.window!
            // Put the first window on screen at a known frame, invisible, then open the second.
            let visible = NSScreen.main!.visibleFrame
            windowA.alphaValue = 0
            windowA.setFrame(NSRect(x: visible.minX + 100, y: visible.maxY - 600, width: 700, height: 500), display: false)
            windowA.orderFront(nil)
            NSDocumentController.shared.addDocument(docB)
            docB.makeWindowControllers()
            let windowB = docB.windowControllers.first!.window!
            windowB.alphaValue = 0
            let a = windowA.frame, b = windowB.frame
            expect(b.size == a.size, "same size as the front window (\(Int(b.width))x\(Int(b.height)))")
            let dx = b.minX - a.minX, dy = a.maxY - b.maxY
            expect(dx > 0 && dx <= 40 && dy >= 0 && dy <= 40, "cascaded just below and right of it (dx \(Int(dx)), dy \(Int(dy)))")

            print("closing the last document window quits the app (D7)")
            var quit = false
            ViewerDocumentController.terminate = { quit = true }
            docA.windowControllers.first?.window?.performClose(nil)
            docB.windowControllers.first?.window?.performClose(nil)
            let quitInTime = await wait(until: { quit }, timeout: 3)
            expect(quitInTime, "app quits within 3 s" + (quitInTime ? "" : " (blocked by \(ViewerDocumentController.idleBlocker() ?? "nothing"))"))
            windowB.orderOut(nil)
            windowA.orderOut(nil)
            docA.close()
            docB.close()
        } catch {
            expect(false, "setup failed: \(error)")
        }
    }
}

var args = Array(CommandLine.arguments.dropFirst())
if let i = args.firstIndex(of: "--web-root"), i + 1 < args.count {
    WebAssets.overrideRoot = URL(fileURLWithPath: args[i + 1], isDirectory: true)
    args.removeSubrange(i...(i + 1))
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    // As in the app: the first controller created becomes NSDocumentController.shared.
    _ = ViewerDocumentController()
    let checks = Checks()
    Task { @MainActor in
        await checks.run()
        print(checks.failures == 0 ? "pp-check: all passed" : "pp-check: \(checks.failures) failed")
        exit(checks.failures == 0 ? 0 : 1)
    }
    app.run()
}
