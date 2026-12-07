import AppKit
import Foundation
import Testing
import UniformTypeIdentifiers
@testable import PreviewPlusCore

/// Copying from the page. Uses a private pasteboard, never the user's.
@MainActor @Suite(.serialized) struct PageClipboardTests {
    let board = NSPasteboard(name: NSPasteboard.Name("previewplus.tests.\(UUID().uuidString)"))

    init() { PageClipboard.pasteboard = board }

    @Test func headingLinksUseTheFileNameAndTheSlug() {
        let file = URL(fileURLWithPath: "/tmp/docs/setup guide.md")
        #expect(PageClipboard.headingLink(fileURL: file, slug: "install", text: "Install", markdown: false)
                == "setup%20guide.md#install")
        #expect(PageClipboard.headingLink(fileURL: file, slug: "11-open-issues", text: "11. Open [issues]", markdown: true)
                == "[11. Open \\[issues\\]](setup%20guide.md#11-open-issues)")
        // Parentheses in a name would end a Markdown link early.
        let odd = URL(fileURLWithPath: "/tmp/notes (draft).md")
        #expect(PageClipboard.headingLink(fileURL: odd, slug: "grüße", text: "Grüße", markdown: true)
                == "[Grüße](notes%20%28draft%29.md#gr%C3%BC%C3%9Fe)")
        // A colon would make the name read as a URL scheme.
        let colon = URL(fileURLWithPath: "/tmp/notes:v2.md")
        #expect(PageClipboard.headingLink(fileURL: colon, slug: "a", text: "A", markdown: false) == "notes%3Av2.md#a")
        // Markup in the heading text stays text in the label.
        #expect(PageClipboard.headingLink(fileURL: colon, slug: "b", text: "Use *foo_bar* `x` <b> & ~y~!", markdown: true)
                == "[Use \\*foo\\_bar\\* \\`x\\` \\<b\\> \\& \\~y\\~\\!](notes%3Av2.md#b)")
    }

    @Test func imagesWithTooManyPixelsGetNoBitmapCopy() {
        #expect(PageClipboard.boundedTIFF(Self.pngHeader(width: 4, height: 4)) == nil, "header only: no pixels to decode")
        #expect(PageClipboard.boundedTIFF(Self.pngHeader(width: 20_000, height: 20_000)) == nil)
        #expect(PageClipboard.boundedTIFF(Data("not an image".utf8)) == nil)
        #expect(PageClipboard.boundedTIFF(Self.png(width: 4, height: 4)) != nil)
    }

    static func png(width: Int, height: Int) -> Data {
        NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            .representation(using: .png, properties: [:])!
    }

    /// A PNG signature and header chunk that claims the given size, with no image data.
    static func pngHeader(width: Int, height: Int) -> Data {
        func be32(_ v: Int) -> [UInt8] { [24, 16, 8, 0].map { UInt8((v >> $0) & 0xff) } }
        func crc32(_ bytes: [UInt8]) -> UInt32 {
            var crc: UInt32 = 0xffff_ffff
            for byte in bytes {
                crc ^= UInt32(byte)
                for _ in 0..<8 { crc = crc & 1 == 1 ? (crc >> 1) ^ 0xedb8_8320 : crc >> 1 }
            }
            return ~crc
        }
        let body: [UInt8] = Array("IHDR".utf8) + be32(width) + be32(height) + [8, 6, 0, 0, 0]
        return Data([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a] + be32(13) + body + be32(Int(crc32(body))))
    }

    @Test func resourcePathsComeOnlyFromResourceURLs() {
        #expect(PageClipboard.resourcePath(fromSource: "viewer://resource/images/a%20b.png") == "images/a b.png")
        #expect(PageClipboard.resourcePath(fromSource: "viewer://resource/pic.png?x=1#y") == "pic.png")
        #expect(PageClipboard.resourcePath(fromSource: "viewer://resource/") == nil)
        #expect(PageClipboard.resourcePath(fromSource: "viewer://document") == nil)
        #expect(PageClipboard.resourcePath(fromSource: "file:///etc/hosts") == nil)
        #expect(PageClipboard.resourcePath(fromSource: "") == nil)
    }

    @Test func copiesTextAndRefusesHugeText() {
        PageClipboard.copyText("npm ci")
        #expect(board.string(forType: .string) == "npm ci")
        PageClipboard.copyText(String(repeating: "x", count: PageClipboard.maxTextBytes + 1))
        #expect(board.string(forType: .string) == "npm ci", "too large: the clipboard keeps what it had")
    }

    @Test func copiesSVGAsImageAndText() {
        PageClipboard.copySVG("<svg xmlns=\"http://www.w3.org/2000/svg\"/>")
        #expect(board.data(forType: NSPasteboard.PasteboardType(UTType.svg.identifier)) != nil)
        #expect(board.string(forType: .string)?.hasPrefix("<svg") == true)
        PageClipboard.copyText("before")
        PageClipboard.copySVG("not svg")
        #expect(board.string(forType: .string) == "before")
    }

    @Test func imageFilesGoThroughTheResourcePolicy() throws {
        let base = try makeTempDir()
        let docs = base.appendingPathComponent("docs", isDirectory: true)
        try FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
        let png = Self.png(width: 4, height: 4)
        try png.write(to: docs.appendingPathComponent("pic.png"))
        try png.write(to: base.appendingPathComponent("outside.png"))
        try Data("text".utf8).write(to: docs.appendingPathComponent("notes.txt"))
        let doc = docs.appendingPathComponent("a.md")
        try Data("# A".utf8).write(to: doc)
        let content = WebDocumentContent(fileURL: doc, resourceTypes: [.image])

        #expect(PageClipboard.copyImageFile(src: "viewer://resource/pic.png", content: content))
        #expect(board.data(forType: NSPasteboard.PasteboardType(UTType.png.identifier)) == png)
        #expect(board.data(forType: .tiff) != nil)

        // A drawing is copied as itself: no bitmap made from it.
        let svg = Data("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"4\" height=\"4\"/>".utf8)
        try svg.write(to: docs.appendingPathComponent("pic.svg"))
        #expect(PageClipboard.copyImageFile(src: "viewer://resource/pic.svg", content: content))
        #expect(board.data(forType: NSPasteboard.PasteboardType(UTType.svg.identifier)) == svg)
        #expect(board.data(forType: .tiff) == nil)

        PageClipboard.copyText("kept")
        for refused in ["viewer://resource/../outside.png", "viewer://resource/%2e%2e/outside.png",
                        "viewer://resource/notes.txt", "viewer://resource/missing.png", "file:///etc/hosts"] {
            #expect(!PageClipboard.copyImageFile(src: refused, content: content), "\(refused)")
        }
        #expect(board.string(forType: .string) == "kept")
    }
}
