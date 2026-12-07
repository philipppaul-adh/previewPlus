// Reading tools in a real web view: Copy on code blocks, copying heading links, document stats,
// and enlarging images and diagrams. Copies go to a private pasteboard, never the user's.
import AppKit
import PreviewPlusCore
import UniformTypeIdentifiers
import WebKit

extension Checks {
    func readingToolsChecks() async throws {
        print("reading tools: copy code, heading links, stats, enlarge")
        let board = NSPasteboard(name: NSPasteboard.Name("previewplus.pp-check.\(UUID().uuidString)"))
        let saved = PageClipboard.pasteboard
        PageClipboard.pasteboard = board
        defer {
            PageClipboard.pasteboard = saved
            board.releaseGlobally()
        }

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pp-check-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let picture = Self.corpus.appendingPathComponent("hostile/inside.png")
        try FileManager.default.copyItem(at: picture, to: folder.appendingPathComponent("inside.png"))
        let file = folder.appendingPathComponent("my plan.md")
        try Data("""
        ---
        draft: true
        ---

        # Plan

        ![pic](inside.png)

        Some words to count here.

        ## Week one

        - [x] first
        - [ ] second

        ```js
        let a = 1
        ```

        ```console
        $ make
        built
        ```

        ## Week two

        - [x] third

        ```mermaid
        flowchart LR
          A --> B
        ```
        """.utf8).write(to: file)

        let f = try openFile(file)
        defer { f.window.orderOut(nil) }
        _ = await wait(until: { f.renders() >= 1 })
        _ = await waitUntilSettled(f.view)

        // Document stats.
        var stats = ""
        for _ in 0..<100 {
            stats = await js(f.view, "document.querySelector('.pp-toc-stats')?.textContent ?? ''")
            if !stats.isEmpty { break }
            try? await Task.sleep(for: .milliseconds(20))
        }
        expect(stats.hasSuffix("words · 1 min · 2 of 3 tasks done"), "stats line under the contents (\(stats))")
        let badges = await js(f.view, """
            [...document.querySelectorAll('.pp-toc-tasks')].map(b => b.previousElementSibling.textContent + '=' + b.textContent + (b.classList.contains('pp-toc-tasks-done') ? '!' : '')).join(',')
            """)
        expect(badges == "Week one=1/2,Week two=1/1!", "each section shows its tasks (\(badges))")
        let selected = await js(f.view, """
            (() => { const range = document.createRange(); range.selectNodeContents(document.querySelector('.markdown-body p:nth-of-type(2)'));
              getSelection().removeAllRanges(); getSelection().addRange(range); return 'ok'; })()
            """)
        var selectionLine = ""
        for _ in 0..<50 {
            try? await Task.sleep(for: .milliseconds(20))
            selectionLine = await js(f.view, "document.querySelector('.pp-toc-stats').textContent")
            if selectionLine.contains("selected") { break }
        }
        expect(selected == "ok" && selectionLine == "5 words selected", "a selection shows its word count (\(selectionLine))")
        _ = await js(f.view, "(getSelection().removeAllRanges(), 'ok')")

        // Copy on code blocks.
        func hoverAndCopy(_ index: Int) async -> String {
            await js(f.view, """
                (() => { const pre = document.querySelectorAll('.markdown-body pre')[\(index)];
                  pre.dispatchEvent(new MouseEvent('mouseover', { bubbles: true }));
                  const button = document.querySelector('.pp-code-copy');
                  if (!button || button.hidden) return 'no button';
                  button.click(); return button.textContent; })()
                """)
        }
        board.clearContents()
        let label = await hoverAndCopy(0)
        expect(await wait(until: { board.string(forType: .string) == "let a = 1" }, timeout: 3) && label == "Copy",
               "Copy puts the code on the clipboard (\(label): \(board.string(forType: .string) ?? "nothing"))")
        board.clearContents()
        let commands = await hoverAndCopy(1)
        expect(await wait(until: { board.string(forType: .string) == "make" }, timeout: 3) && commands == "Copy commands",
               "a terminal session copies its commands only (\(commands): \(board.string(forType: .string) ?? "nothing"))")

        // Copying heading links.
        func clickAnchor(alt: Bool) async {
            _ = await js(f.view, """
                (document.querySelector('#week-one .anchor').dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, altKey: \(alt) })), 'ok')
                """)
        }
        board.clearContents()
        await clickAnchor(alt: false)
        expect(await wait(until: { board.string(forType: .string) == "my%20plan.md#week-one" }, timeout: 3),
               "the # beside a heading copies its link (\(board.string(forType: .string) ?? "nothing"))")
        board.clearContents()
        await clickAnchor(alt: true)
        expect(await wait(until: { board.string(forType: .string) == "[Week one](my%20plan.md#week-one)" }, timeout: 3),
               "Option-click copies a Markdown link (\(board.string(forType: .string) ?? "nothing"))")

        // Enlarging an image.
        _ = await js(f.view, "(scrollTo(0, 0), 'ok')")
        var loaded = false
        for _ in 0..<100 {
            loaded = await js(f.view, "String(document.querySelector('.markdown-body img').complete && document.querySelector('.markdown-body img').naturalWidth > 0)") == "true"
            if loaded { break }
            try? await Task.sleep(for: .milliseconds(20))
        }
        func click(_ selector: String) async -> String {
            await js(f.view, """
                (() => { const el = document.querySelector('\(selector)'); if (!el) return 'missing';
                  el.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true })); return 'ok'; })()
                """)
        }
        func tool(_ name: String) async -> String {
            await js(f.view, "(() => { const b = [...document.querySelectorAll('.pp-lightbox-bar button')].find(b => b.textContent === '\(name)'); if (!b) return 'missing'; b.click(); return 'ok'; })()")
        }
        _ = await click(".markdown-body img")
        let overlay = await js(f.view, "document.querySelector('.pp-lightbox .pp-lightbox-picture')?.tagName ?? 'none'")
        expect(loaded && overlay == "IMG", "clicking an image enlarges it (\(overlay))")
        board.clearContents()
        _ = await tool("Copy Image")
        let png = try Data(contentsOf: picture)
        expect(await wait(until: { board.data(forType: NSPasteboard.PasteboardType(UTType.png.identifier)) == png }, timeout: 3),
               "Copy Image copies the image file")
        _ = await js(f.view, "(document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })), 'ok')")
        expect(await js(f.view, "String(document.querySelector('.pp-lightbox') === null)") == "true", "Esc closes it")

        // Enlarging a diagram.
        _ = await click(".markdown-body .pp-mermaid > svg")
        let diagram = await js(f.view, "document.querySelector('.pp-lightbox .pp-lightbox-picture')?.tagName ?? 'none'")
        expect(diagram.lowercased() == "svg", "clicking a diagram enlarges it (\(diagram))")
        board.clearContents()
        _ = await tool("Copy SVG")
        expect(await wait(until: { board.data(forType: NSPasteboard.PasteboardType(UTType.svg.identifier)) != nil }, timeout: 3),
               "Copy SVG copies the drawing")
        board.clearContents()
        _ = await tool("Copy Image")
        expect(await wait(until: { board.data(forType: .tiff) != nil }, timeout: 5), "Copy Image copies a picture of the diagram")
        _ = await tool("Close")

        // A snapshot copies what the page names: a red marker near the top-left corner comes out
        // red, so the rectangle is neither flipped nor shifted.
        board.clearContents()
        _ = await js(f.view, """
            (() => { const m = document.createElement('div');
              m.style.cssText = 'position:fixed;left:40px;top:30px;width:60px;height:40px;background:rgb(255,0,0);z-index:99';
              document.body.append(m); const r = m.getBoundingClientRect();
              window.webkit.messageHandlers.previewPlus.postMessage({ type: 'copySnapshot', x: r.x, y: r.y, width: r.width, height: r.height });
              return 'ok'; })()
            """)
        _ = await wait(until: { board.data(forType: .tiff) != nil }, timeout: 5)
        // Clearly red; the exact value shifts with the display's colour profile.
        let matches = snapshotCentre(board).map { $0.redComponent > 0.8 && $0.greenComponent < 0.3 && $0.blueComponent < 0.3 } ?? false
        let got = snapshotCentre(board).map { String(format: "%.0f %.0f %.0f", $0.redComponent * 255, $0.greenComponent * 255, $0.blueComponent * 255) } ?? "no image"
        let size = board.data(forType: .tiff).flatMap { NSBitmapImageRep(data: $0) }.map { "\($0.pixelsWide)x\($0.pixelsHigh)" } ?? "-"
        expect(matches, "a snapshot copies the named rectangle (\(got), \(size))")
    }

    private func snapshotCentre(_ board: NSPasteboard) -> NSColor? {
        guard let data = board.data(forType: .tiff), let rep = NSBitmapImageRep(data: data) else { return nil }
        return rep.colorAt(x: rep.pixelsWide / 2, y: rep.pixelsHigh / 2)?.usingColorSpace(.sRGB)
    }
}
