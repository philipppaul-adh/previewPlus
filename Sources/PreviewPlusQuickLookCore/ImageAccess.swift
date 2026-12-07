import Foundation
import UniformTypeIdentifiers

/// Size limits for the images one preview attaches.
public struct ImageLimits: Sendable {
    public var maxImageBytes = 16 * 1024 * 1024
    public var maxTotalBytes = 64 * 1024 * 1024
    public var maxImages = 200
    public init() {}
}

/// Reads the images a preview shows (R11, R20): only regular files of image types whose real path
/// (after `..` and symlinks) lies inside the document's folder tree, within size limits. Mirrors
/// PreviewPlusCore's ResourcePolicy; the extension does not link that module (AppKit, WebKit).
///
/// Quick Look's sandbox grants the extension only the previewed file. Reading the images next to
/// it needs the extension's read-only file entitlement; without it every read fails and the image
/// shows as a placeholder.
final class ImageAccess {
    private let root: URL?
    private let limits: ImageLimits
    private var ids: [URL: String] = [:]
    private var totalBytes = 0
    private(set) var attachments: [String: PreviewAttachment] = [:]

    init(folder: URL?, limits: ImageLimits) {
        root = folder?.standardizedFileURL.resolvingSymlinksInPath()
        self.limits = limits
    }

    /// The attachment id for a relative, percent-encoded path, or nil if it may not or cannot be
    /// read. The same file gets the same id.
    func attach(_ encodedPath: String) -> String? {
        guard let path = encodedPath.removingPercentEncoding,
              let file = Self.resolve(relativePath: path, root: root)
        else { return nil }
        if let id = ids[file.url] { return id }
        guard attachments.count < limits.maxImages,
              file.size <= limits.maxImageBytes, totalBytes + file.size <= limits.maxTotalBytes,
              let data = try? Data(contentsOf: file.url, options: .mappedIfSafe),
              data.count <= limits.maxImageBytes, totalBytes + data.count <= limits.maxTotalBytes
        else { return nil }
        let id = "image\(attachments.count + 1)"
        totalBytes += data.count
        ids[file.url] = id
        attachments[id] = PreviewAttachment(data: data, contentType: file.type)
        return id
    }

    static func resolve(relativePath: String, root: URL?) -> (url: URL, type: UTType, size: Int)? {
        guard let root, !relativePath.isEmpty, !relativePath.hasPrefix("/"), !relativePath.contains("\0") else {
            return nil
        }
        let candidate = root.appendingPathComponent(relativePath, isDirectory: false)
            .standardizedFileURL
            .resolvingSymlinksInPath()
        let rootComponents = root.pathComponents
        let components = candidate.pathComponents
        guard components.count > rootComponents.count,
              Array(components.prefix(rootComponents.count)) == rootComponents,
              let values = try? candidate.resourceValues(forKeys: [.isRegularFileKey, .contentTypeKey, .fileSizeKey]),
              values.isRegularFile == true,
              let type = values.contentType ?? UTType(filenameExtension: candidate.pathExtension),
              type.conforms(to: .image)
        else { return nil }
        return (candidate, type, values.fileSize ?? 0)
    }
}

/// Turns file bytes into text: BOMs, then UTF-8, then Windows-1252. Same rules as
/// PreviewPlusCore's TextDecoding, so the preview reads a file as the app does.
enum TextDecoding {
    static func decode(_ data: Data) -> String {
        if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            return String(decoding: data.dropFirst(3), as: UTF8.self)
        }
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            if let text = String(data: data, encoding: .utf16) { return text }
        }
        if let text = String(data: data, encoding: .utf8) { return text }
        if let text = String(data: data, encoding: .windowsCP1252) { return text }
        return String(decoding: data, as: UTF8.self)
    }
}
