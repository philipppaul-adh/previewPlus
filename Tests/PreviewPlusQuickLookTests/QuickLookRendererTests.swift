import Foundation
import Testing
import UniformTypeIdentifiers
@testable import PreviewPlusQuickLookCore

private let repo = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
private let corpus = repo.appendingPathComponent("corpus")
/// web/dist/quicklook, built by `npm run build` in web/ (scripts/build-app.sh and test.sh run it).
private let resources = repo.appendingPathComponent("web/dist/quicklook")

private func makeRenderer() throws -> QuickLookRenderer {
    guard FileManager.default.fileExists(atPath: resources.appendingPathComponent("render.js").path) else {
        Issue.record("web/dist/quicklook/render.js is missing; run `npm run build` in web/ first")
        throw PreviewError.missingResource("render.js")
    }
    return try QuickLookRenderer(resources: resources)
}

/// The start tags of the page, with quoted attribute values removed, so a payload inside a
/// value (escaped by markdown-it) does not count as an attribute.
private func startTags(_ html: String) -> [String] {
    html.matches(of: /<[a-zA-Z][^>]*>/).map {
        String($0.output).replacing(/"[^"]*"/, with: "\"\"").replacing(/'[^']*'/, with: "''")
    }
}

/// Every `src` value on the page.
private func sources(_ html: String) -> [String] {
    html.matches(of: /\ssrc="([^"]*)"/).map { String($0.output.1) }
}

/// Checks that hold for every page: R18 (no script), R19 (policy, no remote loads).
private func expectInert(_ html: String) {
    #expect(html.contains(#"<meta http-equiv="Content-Security-Policy" content="\#(QuickLookRenderer.contentSecurityPolicy)">"#))
    #expect(QuickLookRenderer.contentSecurityPolicy.contains("default-src 'none'"))
    #expect(!QuickLookRenderer.contentSecurityPolicy.contains("script-src"))
    #expect(html.range(of: "<script", options: .caseInsensitive) == nil)
    let tags = startTags(html)
    let handlers = tags.filter { $0.contains(/\son[a-zA-Z]+\s*=/) }
    #expect(handlers.isEmpty, "event handler attributes: \(handlers)")
    for tag in ["iframe", "object", "embed", "svg", "form", "base", "link", "meta http-equiv=\"refresh\""] {
        #expect(!tags.contains { $0.lowercased().hasPrefix("<\(tag)") }, "unexpected <\(tag)>")
    }
    for src in sources(html) {
        #expect(src.hasPrefix("cid:") || src.hasPrefix("data:image/"), "src \(src) is neither an attachment nor inline")
    }
    #expect(!html.lowercased().contains("href=\"javascript:"))
    #expect(!html.lowercased().contains("href=\"vbscript:"))
}

@Suite struct QuickLookRendererTests {
    @Test func showcaseLooksLikeTheApp() throws {
        let renderer = try makeRenderer()
        let start = Date()
        let page = try renderer.page(forFileAt: corpus.appendingPathComponent("showcase.md"))
        let first = Date().timeIntervalSince(start)
        _ = try renderer.page(forFileAt: corpus.appendingPathComponent("showcase.md"))
        let second = Date().timeIntervalSince(start) - first
        print("showcase.md: first render \(Int(first * 1000)) ms (loads the script), next \(Int(second * 1000)) ms")
        let html = page.html

        expectInert(html)
        #expect(html.contains(#"<meta name="color-scheme" content="light dark">"#))
        #expect(html.contains("--pp-bg: #1e1e1e"), "theme.css with its dark colours is inlined")
        #expect(html.contains(".markdown-body {"), "markdown.css is inlined")
        #expect(html.contains(#"<main class="markdown-body">"#))
        // Highlighted code (R9).
        #expect(html.contains(#"<span class="hljs-keyword">"#))
        #expect(html.matches(of: /class="hljs-/).count > 50)
        // Front matter as a properties table (R10).
        #expect(html.contains(#"<details class="front-matter" open><summary>Properties</summary><table>"#))
        #expect(html.contains("<td>title</td><td>The Harbour Station Handbook</td>"))
        #expect(html.contains(#"<span class="pill">handbook</span>"#))
        #expect(!html.contains("author: Field Team North"))
        // Mermaid stays as code.
        #expect(html.contains(#"<pre class="pp-mermaid-source">"#))
        // Images: the local SVG is attached once, the remote one and one outside the folder are not.
        #expect(page.attachments.count == 1)
        let image = try #require(page.attachments["image1"])
        #expect(image.contentType.conforms(to: .svg))
        #expect(image.data == (try Data(contentsOf: corpus.appendingPathComponent("images/showcase.svg"))))
        #expect(html.matches(of: /src="cid:image1"/).count == 2)
        #expect(html.contains("Remote image not loaded"))
        #expect(html.contains("Image outside the document’s folder"))
        #expect(!html.contains("viewer://"))
        #expect(!html.contains("loading=\"lazy\""))

        if let out = ProcessInfo.processInfo.environment["PP_QL_OUT"] {
            let folder = URL(fileURLWithPath: out, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(html.utf8).write(to: folder.appendingPathComponent("showcase.html"))
            for (id, attachment) in page.attachments {
                try attachment.data.write(to: folder.appendingPathComponent(id))
            }
        }
    }

    @Test func hostileDocumentStaysInert() throws {
        let renderer = try makeRenderer()
        let page = try renderer.page(forFileAt: corpus.appendingPathComponent("hostile/hostile.md"))
        let html = page.html
        expectInert(html)
        // Raw HTML shows as text (R18); front matter values are escaped.
        #expect(html.contains("&lt;script&gt;window.ppPwned = 'script tag'&lt;/script&gt;"))
        #expect(html.contains("<td>title</td><td>&lt;script&gt;"))
        #expect(!html.contains("src=\"https:"))
        #expect(!html.contains("src=\"//"))
        // Only image files inside the folder are attached (R20): inside.png and evil.svg (shown as
        // a picture, where its script cannot run). Not notes.txt, ../code.md, /etc/hosts.
        let attached = Set(page.attachments.values.map(\.contentType))
        #expect(page.attachments.count == 2)
        #expect(attached.contains(.png))
        #expect(attached.contains(where: { $0.conforms(to: .svg) }))
        for attachment in page.attachments.values {
            #expect(attachment.contentType.conforms(to: .image))
        }
    }

    @Test func imagesStayInsideTheFolder() throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("pp-ql-\(UUID().uuidString)", isDirectory: true).resolvingSymlinksInPath()
        let docs = base.appendingPathComponent("docs", isDirectory: true)
        let fm = FileManager.default
        try fm.createDirectory(at: docs.appendingPathComponent("img"), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: base) }
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        try png.write(to: docs.appendingPathComponent("img/a b.png"))
        try png.write(to: base.appendingPathComponent("secret.png"))
        try Data("x".utf8).write(to: docs.appendingPathComponent("notes.txt"))
        try fm.createSymbolicLink(at: docs.appendingPathComponent("link.png"),
                                  withDestinationURL: base.appendingPathComponent("secret.png"))
        try Data(repeating: 0, count: 2048).write(to: docs.appendingPathComponent("big.png"))
        let doc = docs.appendingPathComponent("doc.md")
        try Data("""
            ![a](img/a%20b.png) ![again](./img/../img/a%20b.png) ![link](link.png) ![txt](notes.txt)
            ![up](../secret.png) ![enc](%2e%2e/secret.png) ![big](big.png) ![none](missing.png)
            """.utf8).write(to: doc)

        let renderer = try makeRenderer()
        renderer.imageLimits.maxImageBytes = 1024
        let page = try renderer.page(forFileAt: doc)
        expectInert(page.html)
        #expect(Array(page.attachments.keys) == ["image1"])
        #expect(page.attachments["image1"]?.data == png)
        #expect(page.html.matches(of: /src="cid:image1"/).count == 2)
        #expect(page.html.matches(of: /Image not available in Quick Look/).count == 4) // link, txt, big, none
        #expect(page.html.matches(of: /Image outside the document’s folder/).count == 2) // up, enc
        // Without a folder (text without a file) no image is read.
        #expect(try renderer.page(source: "![a](img/a%20b.png)", folder: nil).attachments.isEmpty)
    }

    @Test func everyAppLanguageIsBundled() throws {
        #expect(try makeRenderer().missingLanguages() == [])
    }

    @Test func readsOtherEncodingsAndShowsOnlyTheStartOfHugeFiles() throws {
        let renderer = try makeRenderer()
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("pp-ql-\(UUID().uuidString).md")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data([0x47, 0x72, 0xFC, 0xDF, 0x65]).write(to: file) // "Grüße" in Windows-1252
        #expect(try renderer.page(forFileAt: file).html.contains("<p>Grüße</p>"))
        #expect(try !renderer.page(forFileAt: file).html.contains(#"<p class="pp-ql-truncated">"#))

        try Data("line one ü\nline two ü\nline three\n".utf8).write(to: file)
        renderer.maxSourceBytes = 20 // inside "line two"
        let html = try renderer.page(forFileAt: file).html
        #expect(html.contains(#"<p class="pp-ql-truncated">Quick Look shows the first 12 bytes of 35 bytes."#))
        #expect(html.contains("<p>line one ü</p>"))
        #expect(!html.contains("line two"))
    }

    @Test func largeDocumentRendersInTime() throws {
        let renderer = try makeRenderer()
        let showcase = try String(contentsOf: corpus.appendingPathComponent("showcase.md"), encoding: .utf8)
        let body = showcase.components(separatedBy: "\n# The Harbour Station Handbook\n").last ?? showcase
        var big = ""
        while big.utf8.count < 5_000_000 { big += body }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("pp-ql-\(UUID().uuidString).md")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data(big.utf8).write(to: file)
        let start = Date()
        let page = try renderer.page(forFileAt: file)
        let seconds = Date().timeIntervalSince(start)
        print("5 MB file: \(Int(seconds * 1000)) ms for the first \(renderer.maxSourceBytes / 1024) KB")
        // The truncation note proves the cap applied. The time limit only catches a hang: on a busy
        // machine a normal run (about 1 s) has taken 8 s. Timing targets belong to check-open.sh.
        #expect(page.html.contains(#"<p class="pp-ql-truncated">"#))
        #expect(seconds < 30)
    }
}
