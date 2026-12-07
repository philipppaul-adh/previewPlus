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
    let checks = Checks()
    Task { @MainActor in
        await checks.run()
        print(checks.failures == 0 ? "pp-check: all passed" : "pp-check: \(checks.failures) failed")
        exit(checks.failures == 0 ? 0 : 1)
    }
    app.run()
}
