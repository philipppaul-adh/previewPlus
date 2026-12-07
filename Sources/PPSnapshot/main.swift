// Renders a document to PNG in light and dark mode through the app's real renderer
// (docs/intend.md §7.2). Usage:
//
//   pp-snapshot <file> --out <dir> [--web-root <dir>] [--width 900] [--max-height 8000]
//               [--appearance light|dark|both] [--text-out <file>] [--eval <js>]
//
// --eval runs a JavaScript expression after rendering and prints its result.
// Writes <dir>/<file-name>.light.png and/or .dark.png and prints the render time per appearance.
import AppKit
import PreviewPlusCore
import WebKit

struct Options {
    var file: URL
    var out: URL
    var width: CGFloat = 900
    var maxHeight: CGFloat = 8000
    var appearances: [String] = ["light", "dark"]
    var textOut: URL?
    var eval: String?
}

func parseOptions() -> Options {
    var args = Array(CommandLine.arguments.dropFirst())
    var file: URL?
    var out = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    var options = Options(file: URL(fileURLWithPath: "/"), out: out)
    while !args.isEmpty {
        let arg = args.removeFirst()
        func value() -> String {
            guard !args.isEmpty else { fail("missing value for \(arg)") }
            return args.removeFirst()
        }
        switch arg {
        case "--out": out = URL(fileURLWithPath: value(), isDirectory: true)
        case "--web-root": WebAssets.overrideRoot = URL(fileURLWithPath: value(), isDirectory: true)
        case "--width": options.width = CGFloat(Double(value()) ?? 900)
        case "--max-height": options.maxHeight = CGFloat(Double(value()) ?? 8000)
        case "--text-out": options.textOut = URL(fileURLWithPath: value())
        case "--eval": options.eval = value()
        case "--appearance":
            let v = value()
            options.appearances = v == "both" ? ["light", "dark"] : [v]
        default:
            if arg.hasPrefix("--") { fail("unknown option \(arg)") }
            file = URL(fileURLWithPath: arg)
        }
    }
    guard let file else { fail("usage: pp-snapshot <file> --out <dir> [--web-root <dir>]") }
    options.file = file.standardizedFileURL
    options.out = out
    return options
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("pp-snapshot: \(message)\n".utf8))
    exit(1)
}

@MainActor
final class Snapshotter {
    let options: Options
    var queue: [String]
    var window: NSWindow?
    var renderer: (any DocumentRenderer)?
    var started = Date()
    /// Last time the page was still busy after its first paint; nil when it never was.
    var settledAt: Date?

    init(options: Options) {
        self.options = options
        self.queue = options.appearances
    }

    func next() {
        guard !queue.isEmpty else { exit(0) }
        let appearance = queue.removeFirst()
        guard let type = RendererRegistry.rendererType(forFile: options.file) else {
            fail("no renderer for \(options.file.path)")
        }
        let renderer = type.init()
        self.renderer = renderer
        let view: NSView
        do { view = try renderer.makeView(for: options.file) } catch { fail("\(error.localizedDescription)") }
        guard let webDocument = view as? ViewerWebView else { fail("renderer does not use a web view") }

        let window = NSWindow(
            contentRect: NSRect(x: -20000, y: -20000, width: options.width, height: 900),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
        window.contentView = view
        window.orderBack(nil)
        self.window = window
        started = Date()

        var done = false
        webDocument.onRendered = { [weak self] in
            guard let self, !done else { return }
            done = true
            let ms = Int(Date().timeIntervalSince(self.started) * 1000)
            print("\(appearance): rendered in \(ms) ms")
            self.whenSettled(webDocument.webView, appearance: appearance) {
                self.loadImages(webDocument.webView) {
                    self.capture(webDocument.webView, window: window, appearance: appearance)
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) {
            if !done { fail("timed out waiting for render (\(appearance))") }
        }
    }

    /// Waits while the page finishes work after its first paint, such as colouring code (R9).
    func whenSettled(_ webView: WKWebView, appearance: String, then: @escaping @MainActor () -> Void) {
        webView.evaluateJavaScript("document.documentElement.dataset.ppPending ?? ''") { [self] result, _ in
            MainActor.assumeIsolated {
                if (result as? String ?? "").isEmpty {
                    if let settled = self.settledAt {
                        let ms = Int(settled.timeIntervalSince(self.started) * 1000)
                        print("\(appearance): code coloured after \(ms) ms")
                        self.settledAt = nil
                    }
                    return then()
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) {
                    MainActor.assumeIsolated {
                        self.settledAt = Date()
                        self.whenSettled(webView, appearance: appearance, then: then)
                    }
                }
            }
        }
    }

    /// Images load lazily, so those below the first screen have no height yet. Load them all
    /// before measuring, or the capture would cut off the end of the page.
    func loadImages(_ webView: WKWebView, then: @escaping @MainActor () -> Void) {
        let script = """
        await Promise.all([...document.images].map((image) => {
            image.loading = 'eager';
            return image.complete ? null : new Promise((done) => {
                image.addEventListener('load', done, { once: true });
                image.addEventListener('error', done, { once: true });
                setTimeout(done, 2000);
            });
        }));
        """
        webView.callAsyncJavaScript(script, arguments: [:], in: nil, in: .page) { _ in
            MainActor.assumeIsolated { then() }
        }
    }

    func capture(_ webView: WKWebView, window: NSWindow, appearance: String) {
        if let textOut = options.textOut {
            // Text as the page shows it, for comparing with the source file.
            webView.evaluateJavaScript("document.querySelector('.markdown-body').innerText") { result, _ in
                try? Data(((result as? String) ?? "").utf8).write(to: textOut)
            }
        }
        if let script = options.eval {
            webView.evaluateJavaScript(script) { result, error in
                print("\(appearance): eval = \(result.map { String(describing: $0) } ?? String(describing: error))")
            }
        }
        webView.evaluateJavaScript("document.documentElement.scrollHeight") { [self] result, _ in
            MainActor.assumeIsolated {
                let full = CGFloat((result as? NSNumber)?.doubleValue ?? 900)
                if full > self.options.maxHeight {
                    FileHandle.standardError.write(Data("pp-snapshot: page is \(Int(full)) px tall; capturing the first \(Int(self.options.maxHeight)) px\n".utf8))
                }
                let height = min(full, self.options.maxHeight)
                window.setContentSize(NSSize(width: self.options.width, height: max(height, 200)))
                window.contentView?.layoutSubtreeIfNeeded()
                // Give WebKit a moment to lay out and paint at the new size.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    let config = WKSnapshotConfiguration()
                    config.afterScreenUpdates = true
                    webView.takeSnapshot(with: config) { image, error in
                        MainActor.assumeIsolated {
                            guard let image else { fail("snapshot failed: \(String(describing: error))") }
                            self.write(image, appearance: appearance)
                            window.orderOut(nil)
                            self.window = nil
                            self.renderer = nil
                            self.next()
                        }
                    }
                }
            }
        }
    }

    func write(_ image: NSImage, appearance: String) {
        guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:])
        else { fail("could not encode PNG") }
        try? FileManager.default.createDirectory(at: options.out, withIntermediateDirectories: true)
        let name = options.file.deletingPathExtension().lastPathComponent
        let target = options.out.appendingPathComponent("\(name).\(appearance).png")
        do { try png.write(to: target) } catch { fail("could not write \(target.path): \(error)") }
        print(target.path)
    }
}

let options = parseOptions()
MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let snapshotter = Snapshotter(options: options)
    DispatchQueue.main.async { snapshotter.next() }
    withExtendedLifetime(snapshotter) { app.run() }
}
