import Foundation
import UniformTypeIdentifiers
import WebKit

/// What one web view may load besides the bundled assets.
public struct WebDocumentContent: Sendable {
    /// The opened file, served at `viewer://document`.
    public var fileURL: URL
    /// Folder tree that `viewer://resource/...` may read from (R20).
    public var resourceRoot: URL
    /// Types `viewer://resource/...` may serve (R20).
    public var resourceTypes: [UTType]

    public init(fileURL: URL, resourceRoot: URL, resourceTypes: [UTType]) {
        self.fileURL = fileURL
        self.resourceRoot = resourceRoot
        self.resourceTypes = resourceTypes
    }
}

/// Serves everything the web view loads through one custom scheme (docs/intend.md §5). Shared by
/// all web-based renderers.
///
/// | URL                                | Returns                               |
/// |------------------------------------|---------------------------------------|
/// | `viewer://app/<path>`              | Bundled HTML, CSS, JS                 |
/// | `viewer://document`                | Text of the opened file, as UTF-8     |
/// | `viewer://resource/<relative path>`| Image next to the document            |
@MainActor
final class ViewerSchemeHandler: NSObject, WKURLSchemeHandler {
    nonisolated static let scheme = "viewer"

    /// Content security policy for the app pages (R19). Sent as a header and repeated in the HTML.
    nonisolated static let contentSecurityPolicy = [
        "default-src 'none'",
        "script-src 'self'",
        "style-src 'self' 'unsafe-inline'",
        "img-src viewer://resource data:",
        "font-src 'self'",
        "connect-src viewer://document viewer://app",
        "base-uri 'none'",
        "form-action 'none'",
        "frame-ancestors 'none'",
    ].joined(separator: "; ")

    let assetsRoot: URL
    var content: WebDocumentContent
    private var activeTasks = Set<ObjectIdentifier>()

    init(assetsRoot: URL, content: WebDocumentContent) {
        self.assetsRoot = assetsRoot
        self.content = content
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        let id = ObjectIdentifier(urlSchemeTask)
        activeTasks.insert(id)
        let request = urlSchemeTask.request
        let assetsRoot = self.assetsRoot
        let content = self.content

        Task {
            let response = await Task.detached(priority: .userInitiated) {
                Self.respond(to: request, assetsRoot: assetsRoot, content: content)
            }.value
            // The web view may have cancelled the task meanwhile; answering it then raises.
            guard self.activeTasks.remove(id) != nil else { return }
            urlSchemeTask.didReceive(response.http)
            urlSchemeTask.didReceive(response.body)
            urlSchemeTask.didFinish()
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {
        activeTasks.remove(ObjectIdentifier(urlSchemeTask))
    }

    // MARK: - Routing (runs off the main thread)

    struct Response: @unchecked Sendable {
        let http: HTTPURLResponse
        let body: Data
    }

    nonisolated static func respond(to request: URLRequest, assetsRoot: URL, content: WebDocumentContent) -> Response {
        guard let url = request.url, url.scheme == scheme else {
            return status(404, url: request.url)
        }
        let path = String(url.path.drop(while: { $0 == "/" }))

        switch url.host {
        case "app":
            let root = assetsRoot.standardizedFileURL.resolvingSymlinksInPath()
            let file = root.appendingPathComponent(path).standardizedFileURL.resolvingSymlinksInPath()
            guard ResourcePolicy.isInside(file, root: root),
                  let data = try? Data(contentsOf: file)
            else { return status(404, url: url) }
            var headers = ["Content-Type": mimeType(for: file)]
            if file.pathExtension == "html" {
                headers["Content-Security-Policy"] = contentSecurityPolicy
            }
            return ok(url: url, data: data, headers: headers)

        case "document":
            guard let data = try? Data(contentsOf: content.fileURL) else {
                return status(404, url: url)
            }
            let text = TextDecoding.decode(data)
            return ok(url: url, data: Data(text.utf8), headers: [
                "Content-Type": "text/plain; charset=utf-8",
                "Access-Control-Allow-Origin": "*",
            ])

        case "resource":
            guard let file = ResourcePolicy.resolve(
                relativePath: path, root: content.resourceRoot, allowedTypes: content.resourceTypes),
                let data = try? Data(contentsOf: file)
            else { return status(404, url: url) }
            return ok(url: url, data: data, headers: ["Content-Type": mimeType(for: file)])

        default:
            return status(404, url: url)
        }
    }

    nonisolated static func mimeType(for file: URL) -> String {
        switch file.pathExtension.lowercased() {
        case "html": return "text/html; charset=utf-8"
        case "js", "mjs": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json": return "application/json"
        case "svg": return "image/svg+xml"
        case "woff2": return "font/woff2"
        default:
            return UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        }
    }

    private nonisolated static func ok(url: URL, data: Data, headers: [String: String]) -> Response {
        var all = headers
        all["Cache-Control"] = "no-store"
        all["Content-Length"] = String(data.count)
        return Response(
            http: HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: all)!,
            body: data
        )
    }

    private nonisolated static func status(_ code: Int, url: URL?) -> Response {
        let url = url ?? URL(string: "viewer://invalid")!
        return Response(
            http: HTTPURLResponse(url: url, statusCode: code, httpVersion: "HTTP/1.1", headerFields: [
                "Content-Type": "text/plain; charset=utf-8",
                "Access-Control-Allow-Origin": "*",
                "Cache-Control": "no-store",
            ])!,
            body: Data()
        )
    }
}
