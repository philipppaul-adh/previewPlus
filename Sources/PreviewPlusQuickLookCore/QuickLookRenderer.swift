import Foundation
import JavaScriptCore
import UniformTypeIdentifiers

/// An image the preview page refers to as `cid:<key>`.
public struct PreviewAttachment: Sendable, Equatable {
    public let data: Data
    public let contentType: UTType
}

/// A complete HTML page for Quick Look, with the images it shows.
public struct PreviewPage: Sendable {
    public let html: String
    /// Keyed by attachment id; the page links each as `cid:<id>`.
    public let attachments: [String: PreviewAttachment]
}

public enum PreviewError: Error, CustomStringConvertible {
    case missingResource(String)
    case script(String)

    public var description: String {
        switch self {
        case .missingResource(let name): "missing resource \(name)"
        case .script(let message): "renderer failed: \(message)"
        }
    }
}

/// Renders Markdown to a static HTML page in JavaScriptCore, with the app's markdown-it setup,
/// highlighting and styles (web/src/quicklook). The page is finished HTML: it holds no script and
/// its policy forbids script, whether or not Quick Look would run it.
///
/// Safety (R18 to R21): markdown-it runs with `html: false`; the page has a policy that allows
/// no script, no network and images only from attachments (`cid:`) and `data:`; images come
/// only from the document's folder tree and only of image types (ImageAccess).
public final class QuickLookRenderer: @unchecked Sendable {
    /// The page's content security policy. Also sent as a `<meta>` (Quick Look takes no headers).
    public static let contentSecurityPolicy =
        "default-src 'none'; style-src 'unsafe-inline'; img-src cid: data:; base-uri 'none'; form-action 'none'"

    /// Only this much of a file is read and shown, so a huge file previews in about half a
    /// second; the page then says that it shows only the start.
    public var maxSourceBytes = 512 * 1024
    public var imageLimits = ImageLimits()

    private let script: String
    private let css: String
    private let lock = NSLock()
    /// Made on first use and kept, so later previews skip loading the script. Guarded by `lock`.
    private var context: JSContext?
    private var renderFunction: JSValue?

    /// `resources` holds `render.js` and `preview.css` from web/dist/quicklook.
    public init(resources: URL) throws {
        func load(_ name: String) throws -> String {
            guard let text = try? String(contentsOf: resources.appendingPathComponent(name), encoding: .utf8) else {
                throw PreviewError.missingResource(name)
            }
            return text
        }
        script = try load("render.js")
        css = try load("preview.css")
    }

    /// Reads the file and renders it. Images are read from the file's folder.
    public func page(forFileAt url: URL) throws -> PreviewPage {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var data = try handle.read(upToCount: maxSourceBytes + 1) ?? Data()
        var fileBytes: Int?
        if data.count > maxSourceBytes {
            fileBytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? data.count
            data = data.prefix(maxSourceBytes)
            if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
                data = data.prefix(data.count & ~1) // whole UTF-16 code units
            } else if let newline = data.lastIndex(of: 0x0A) {
                data = data.prefix(through: newline) // whole lines, so no UTF-8 sequence is split
            }
        }
        return try page(source: TextDecoding.decode(data), folder: url.deletingLastPathComponent(),
                        truncatedFrom: fileBytes)
    }

    /// Renders Markdown text. With `folder` nil, every local image shows as a placeholder.
    /// `truncatedFrom` is the full file's size when `source` is only its start.
    public func page(source: String, folder: URL?, truncatedFrom fileBytes: Int? = nil) throws -> PreviewPage {
        let images = ImageAccess(folder: folder, limits: imageLimits)
        var body = try renderBody(source) { images.attach($0) }
        if let fileBytes {
            let shown = ByteCountFormatter.string(fromByteCount: Int64(source.utf8.count), countStyle: .file)
            let total = ByteCountFormatter.string(fromByteCount: Int64(fileBytes), countStyle: .file)
            body = "<p class=\"pp-ql-truncated\">Quick Look shows the first \(shown) of \(total). "
                + "Open the file to see all of it.</p>\n" + body
        }
        return PreviewPage(html: Self.wrap(body: body, css: css), attachments: images.attachments)
    }

    /// The HTML for `<main class="markdown-body">`. `resolveImage` maps a relative image path
    /// (percent-encoded, as markdown-it normalized it) to an attachment id, or nil.
    func renderBody(_ source: String, resolveImage: @escaping (String) -> String?) throws -> String {
        lock.lock()
        defer { lock.unlock() }
        let (context, render) = try prepare()
        let resolve: @convention(block) (String) -> String? = { path in resolveImage(path) }
        context.exception = nil
        let result = render.call(withArguments: [source, unsafeBitCast(resolve, to: AnyObject.self)])
        if let exception = context.exception {
            context.exception = nil
            throw PreviewError.script(exception.toString() ?? "unknown error")
        }
        guard let result, result.isString, let html = result.toString() else {
            throw PreviewError.script("no result")
        }
        return html
    }

    private func prepare() throws -> (JSContext, JSValue) {
        if let context, let renderFunction { return (context, renderFunction) }
        guard let context = JSContext() else { throw PreviewError.script("no JavaScript context") }
        context.name = "previewPlus Quick Look"
        context.evaluateScript(script, withSourceURL: URL(string: "previewplus-quicklook:render.js"))
        if let exception = context.exception { throw PreviewError.script(exception.toString() ?? "load failed") }
        guard let api = context.objectForKeyedSubscript("previewPlusQuickLook"), !api.isUndefined,
              let render = api.objectForKeyedSubscript("render"), !render.isUndefined
        else { throw PreviewError.script("render function missing") }
        self.context = context
        renderFunction = render
        return (context, render)
    }

    /// Languages highlight.ts knows that the Quick Look bundle lacks (for tests).
    func missingLanguages() throws -> [String] {
        lock.lock()
        defer { lock.unlock() }
        let (context, _) = try prepare()
        return context.evaluateScript("previewPlusQuickLook.missingLanguages()")?.toArray()?.compactMap { $0 as? String } ?? []
    }

    static func wrap(body: String, css: String) -> String {
        """
        <!DOCTYPE html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="\(contentSecurityPolicy)">
        <meta name="color-scheme" content="light dark">
        <style>
        \(css)
        </style>
        </head>
        <body>
        <main class="markdown-body">
        \(body)
        </main>
        </body>
        </html>
        """
    }
}
