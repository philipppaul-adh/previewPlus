import AppKit
import UniformTypeIdentifiers

/// One renderer per format (D3). The shell picks a renderer by content type and knows nothing
/// about the format itself. Adding a format means adding a type that conforms to this protocol,
/// listing it in `RendererRegistry.all`, and adding an `Info.plist` entry.
@MainActor
public protocol DocumentRenderer: AnyObject {
    /// Content types this renderer handles. Subtypes match too.
    nonisolated static var contentTypes: [UTType] { get }
    /// File extensions (lowercase, no dot) this renderer handles even when the system maps them
    /// to no known type, such as `mkd`.
    nonisolated static var fileExtensions: [String] { get }
    /// Human-readable format name, used in menus such as "Make Default App for Markdown".
    nonisolated static var formatName: String { get }

    init()

    /// Builds the view for a file. Called once per window.
    func makeView(for fileURL: URL) throws -> NSView

    /// Called by the file watcher when the file changed on disk. `fileURL` is the file's current
    /// location, which differs from the one given to `makeView` if the user moved or renamed it.
    func reload(fileURL: URL)
}

public enum RendererRegistry {
    /// Every renderer the app ships. Order matters only when two renderers claim the same type.
    nonisolated(unsafe) public static let all: [any DocumentRenderer.Type] = [
        MarkdownRenderer.self,
    ]

    public static func rendererType(for type: UTType) -> (any DocumentRenderer.Type)? {
        all.first { renderer in renderer.contentTypes.contains { type.conforms(to: $0) } }
    }

    public static func rendererType(forTypeName typeName: String) -> (any DocumentRenderer.Type)? {
        UTType(typeName).flatMap(rendererType(for:))
    }

    /// Resolves the type of a file on disk, falling back to its extension.
    public static func rendererType(forFile url: URL) -> (any DocumentRenderer.Type)? {
        if let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType,
           let renderer = rendererType(for: type) {
            return renderer
        }
        if let renderer = UTType(filenameExtension: url.pathExtension).flatMap(rendererType(for:)) {
            return renderer
        }
        let ext = url.pathExtension.lowercased()
        return all.first { $0.fileExtensions.contains(ext) }
    }
}
