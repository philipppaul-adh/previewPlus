import AppKit
import UniformTypeIdentifiers

/// Renders Markdown in a web view with bundled assets (D2, D4). All Markdown-specific logic of the
/// app lives here and in `web/src/markdown`.
@MainActor
public final class MarkdownRenderer: DocumentRenderer {
    nonisolated public static let contentTypes: [UTType] = [
        UTType(importedAs: "net.daringfireball.markdown", conformingTo: .plainText),
    ]
    nonisolated public static let fileExtensions = ["md", "markdown", "mdown", "mkd", "mkdn"]
    nonisolated public static let formatName = "Markdown"

    private weak var view: ViewerWebView?

    public init() {}

    public func makeView(for fileURL: URL) throws -> NSView {
        let view = try ViewerWebView(
            entryPage: "markdown/index.html",
            content: WebDocumentContent(fileURL: fileURL, resourceTypes: [.image])
        )
        self.view = view
        return view
    }

    public func reload(fileURL: URL) {
        view?.reloadDocument(fileURL: fileURL)
    }
}
