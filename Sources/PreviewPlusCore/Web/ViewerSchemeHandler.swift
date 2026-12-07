import Foundation
import UniformTypeIdentifiers
import WebKit

/// What one web view may load besides the bundled assets.
public struct WebDocumentContent: Sendable {
    /// The opened file, served at `viewer://document`.
    public var fileURL: URL
    /// Types `viewer://resource/...` may serve from the document's folder tree (R20).
    public var resourceTypes: [UTType]
    /// Extra `connect-src` entries for this page's policy, such as `viewer://rows` for CSV.
    public var connectSources: [String]
    /// Largest file `viewer://document` serves. Bigger files get an error page instead.
    public var maxDocumentBytes: Int
    /// Largest image `viewer://resource/...` serves; bigger ones show as missing.
    public var maxResourceBytes: Int

    /// Folder tree that `viewer://resource/...` may read from (R20).
    public var resourceRoot: URL { fileURL.deletingLastPathComponent() }

    public init(fileURL: URL, resourceTypes: [UTType], connectSources: [String] = [],
                maxDocumentBytes: Int = 100 * 1024 * 1024, maxResourceBytes: Int = 64 * 1024 * 1024) {
        self.fileURL = fileURL
        self.resourceTypes = resourceTypes
        self.connectSources = connectSources
        self.maxDocumentBytes = maxDocumentBytes
        self.maxResourceBytes = maxResourceBytes
    }

    /// Content security policy for the app page (R19). Sent as a header; each page's HTML repeats
    /// it in a meta tag, and the browser enforces both.
    public var contentSecurityPolicy: String {
        [
            "default-src 'none'",
            "script-src 'self'",
            "style-src 'self' 'unsafe-inline'",
            "img-src viewer://resource data:",
            "font-src 'self'",
            (["connect-src viewer://document viewer://app"] + connectSources).joined(separator: " "),
            "base-uri 'none'",
            "form-action 'none'",
            "frame-ancestors 'none'",
        ].joined(separator: "; ")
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

    let assetsRoot: URL
    var content: WebDocumentContent
    /// Told of every URL the page asks for. Used by pp-check.
    var onRequest: ((URL) -> Void)?
    private var activeTasks = Set<ObjectIdentifier>()

    init(assetsRoot: URL, content: WebDocumentContent) {
        self.assetsRoot = assetsRoot
        self.content = content
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        let id = ObjectIdentifier(urlSchemeTask)
        activeTasks.insert(id)
        let request = urlSchemeTask.request
        if let url = request.url { onRequest?(url) }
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
                headers["Content-Security-Policy"] = content.contentSecurityPolicy
            }
            return ok(url: url, data: data, headers: headers)

        case "document":
            let data: Data
            switch readRegularFile(content.fileURL, maxBytes: content.maxDocumentBytes) {
            case .success(let read): data = read
            case .failure(.tooLarge): return status(413, url: url)
            case .failure(.noPermission): return status(403, url: url)
            case .failure: return status(404, url: url)
            }
            return ok(url: url, data: TextDecoding.utf8Data(data), headers: [
                "Content-Type": "text/plain; charset=utf-8",
                "Access-Control-Allow-Origin": "*",
            ])

        case "resource":
            // The same guarded read as the document: a file swapped for a FIFO or grown huge after
            // the policy check cannot hang the handler or fill memory.
            guard let file = ResourcePolicy.resolve(
                relativePath: path, root: content.resourceRoot, allowedTypes: content.resourceTypes),
                case .success(let data) = readRegularFile(file, maxBytes: content.maxResourceBytes)
            else { return status(404, url: url) }
            return ok(url: url, data: data, headers: ["Content-Type": mimeType(for: file)])

        default:
            return status(404, url: url)
        }
    }

    enum ReadError: Error { case unreadable, noPermission, notRegularFile, tooLarge }

    /// Reads a file only if it is a regular file below `maxBytes`. Opening without blocking and
    /// checking the open descriptor keeps FIFOs, devices and huge files from hanging the app.
    nonisolated static func readRegularFile(_ url: URL, maxBytes: Int) -> Result<Data, ReadError> {
        let fd = open(url.path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return .failure(errno == EACCES || errno == EPERM ? .noPermission : .unreadable) }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0 else { return .failure(.unreadable) }
        guard (info.st_mode & S_IFMT) == S_IFREG else { return .failure(.notRegularFile) }
        guard info.st_size <= maxBytes else { return .failure(.tooLarge) }
        guard let data = try? handle.readToEnd() else { return .success(Data()) }
        return data.count <= maxBytes ? .success(data) : .failure(.tooLarge)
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
        all["X-DNS-Prefetch-Control"] = "off" // R19: no DNS lookups for link hosts either
        all["X-Content-Type-Options"] = "nosniff"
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
