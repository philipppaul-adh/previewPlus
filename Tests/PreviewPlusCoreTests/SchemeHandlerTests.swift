import Foundation
import Testing
import UniformTypeIdentifiers
@testable import PreviewPlusCore

@Suite struct SchemeHandlerTests {
    let assets: URL
    let doc: URL
    let content: WebDocumentContent

    init() throws {
        let base = try makeTempDir()
        assets = base.appendingPathComponent("web", isDirectory: true)
        let docs = base.appendingPathComponent("docs", isDirectory: true)
        let fm = FileManager.default
        try fm.createDirectory(at: assets.appendingPathComponent("markdown"), withIntermediateDirectories: true)
        try fm.createDirectory(at: docs, withIntermediateDirectories: true)
        try Data("<!DOCTYPE html>".utf8).write(to: assets.appendingPathComponent("markdown/index.html"))
        try Data("x".utf8).write(to: assets.appendingPathComponent("markdown/viewer.js"))
        try Data("secret".utf8).write(to: base.appendingPathComponent("secret.txt"))
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: docs.appendingPathComponent("pic.png"))
        doc = docs.appendingPathComponent("a.md")
        try Data("# Grüße".utf8).write(to: doc)
        content = WebDocumentContent(fileURL: doc, resourceTypes: [.image])
    }

    func get(_ url: String, content: WebDocumentContent? = nil) -> ViewerSchemeHandler.Response {
        ViewerSchemeHandler.respond(to: URLRequest(url: URL(string: url)!), assetsRoot: assets,
                                    content: content ?? self.content)
    }

    @Test func servesAppPagesWithPolicy() {
        let r = get("viewer://app/markdown/index.html")
        #expect(r.http.statusCode == 200)
        #expect(r.http.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("text/html") == true)
        let csp = r.http.value(forHTTPHeaderField: "Content-Security-Policy") ?? ""
        #expect(csp.contains("default-src 'none'"))
        #expect(csp.contains("script-src 'self'"))
        #expect(get("viewer://app/markdown/viewer.js").http.value(forHTTPHeaderField: "Content-Type")?
            .hasPrefix("text/javascript") == true)
    }

    @Test func appRouteStaysInsideAssets() {
        #expect(get("viewer://app/../secret.txt").http.statusCode == 404)
        #expect(get("viewer://app/%2e%2e/secret.txt").http.statusCode == 404)
        #expect(get("viewer://app/markdown/../../secret.txt").http.statusCode == 404)
    }

    @Test func servesDocumentAsUTF8() {
        let r = get("viewer://document")
        #expect(r.http.statusCode == 200)
        #expect(String(data: r.body, encoding: .utf8) == "# Grüße")
        #expect(r.http.value(forHTTPHeaderField: "Content-Length") == String(r.body.count))
    }

    @Test func refusesOversizedDocuments() {
        var small = content
        small.maxDocumentBytes = 3
        #expect(get("viewer://document", content: small).http.statusCode == 413)
    }

    /// R4: a document that became unreadable after it opened gets a permission message.
    @Test func unreadableDocumentIs403() {
        guard getuid() != 0 else { return } // root reads anything
        chmod(doc.path, 0)
        defer { chmod(doc.path, 0o644) }
        #expect(get("viewer://document").http.statusCode == 403)
    }

    /// R19: the page's meta policy and the header policy say the same, so neither can drift
    /// into allowing more. frame-ancestors only works as a header.
    @Test func metaPolicyMatchesHeaderPolicy() throws {
        let page = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("web/src/markdown/index.html")
        let html = try String(contentsOf: page, encoding: .utf8)
        let meta = try #require(html.firstMatch(of: /http-equiv="Content-Security-Policy" content="([^"]+)"/)).1
        let header = content.contentSecurityPolicy.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        #expect(meta.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
                == header.filter { !$0.hasPrefix("frame-ancestors") })
        #expect(html.contains(#"<meta http-equiv="x-dns-prefetch-control" content="off">"#))
    }

    @Test func pagesTurnOffDNSPrefetchAndSniffing() {
        let r = get("viewer://app/markdown/index.html")
        #expect(r.http.value(forHTTPHeaderField: "X-DNS-Prefetch-Control") == "off")
        #expect(r.http.value(forHTTPHeaderField: "X-Content-Type-Options") == "nosniff")
    }

    /// R20: images are read with the same guards as the document.
    @Test func refusesOversizedImages() {
        var small = content
        small.maxResourceBytes = 3
        #expect(get("viewer://resource/pic.png").http.statusCode == 200)
        #expect(get("viewer://resource/pic.png", content: small).http.statusCode == 404)
    }

    @Test func refusesNonRegularDocuments() {
        let dir = WebDocumentContent(fileURL: doc.deletingLastPathComponent(), resourceTypes: [.image])
        #expect(get("viewer://document", content: dir).http.statusCode == 404)
    }

    @Test func servesImagesOnlyFromDocumentFolder() {
        #expect(get("viewer://resource/pic.png").http.statusCode == 200)
        #expect(get("viewer://resource/a.md").http.statusCode == 404)
        #expect(get("viewer://resource/../secret.txt").http.statusCode == 404)
        #expect(get("viewer://resource/%2E%2E/secret.txt").http.statusCode == 404)
    }

    @Test func unknownRoutesAre404() {
        #expect(get("viewer://rows?start=0&end=10").http.statusCode == 404)
        #expect(get("https://example.com/").http.statusCode == 404)
    }

    @Test func connectSourcesExtendPolicy() {
        let csv = WebDocumentContent(fileURL: doc, resourceTypes: [], connectSources: ["viewer://rows"])
        #expect(csv.contentSecurityPolicy.contains("connect-src viewer://document viewer://app viewer://rows"))
    }
}

@Suite struct UTF8PassThroughTests {
    @Test func validUTF8IsReturnedUnchanged() {
        let data = Data("# ok ✓".utf8)
        #expect(TextDecoding.utf8Data(data) == data)
    }

    @Test func bomIsStrippedAndLatin1Converted() {
        #expect(TextDecoding.utf8Data(Data([0xEF, 0xBB, 0xBF, 0x41])) == Data("A".utf8))
        #expect(TextDecoding.utf8Data(Data([0x63, 0x61, 0x66, 0xE9])) == Data("café".utf8))
    }
}
