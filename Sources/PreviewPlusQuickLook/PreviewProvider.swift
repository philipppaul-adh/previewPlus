import Foundation
import QuickLookUI
import UniformTypeIdentifiers
import PreviewPlusQuickLookCore

/// Quick Look preview extension (data-based, macOS 12+): Space on a Markdown file in Finder shows
/// it with previewPlus's styles. Info.plist names this class as NSExtensionPrincipalClass.
@objc(PreviewProvider)
final class PreviewProvider: QLPreviewProvider, QLPreviewingController {
    /// One renderer per extension process; it keeps its JavaScript context between previews.
    private static let renderer = Result {
        try QuickLookRenderer(resources: Bundle.main.resourceURL ?? Bundle.main.bundleURL)
    }

    func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {
        let renderer = try Self.renderer.get()
        let url = request.fileURL
        return QLPreviewReply(dataOfContentType: .html, contentSize: CGSize(width: 880, height: 1000)) { reply in
            let page = try renderer.page(forFileAt: url)
            reply.stringEncoding = .utf8
            reply.attachments = page.attachments.mapValues {
                QLPreviewReplyAttachment(data: $0.data, contentType: $0.contentType)
            }
            return Data(page.html.utf8)
        }
    }
}
