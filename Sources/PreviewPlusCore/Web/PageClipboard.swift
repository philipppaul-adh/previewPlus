import AppKit
import UniformTypeIdentifiers

/// Writes what the page asks to copy (code, heading links, images, diagrams) to the pasteboard.
/// The page cannot reach the clipboard itself under the `viewer:` scheme. Everything it sends is
/// treated as untrusted: sizes are capped, and image files go through `ResourcePolicy` again (R20).
@MainActor
public enum PageClipboard {
    /// The pasteboard to write to. pp-check swaps in a private one so it never touches the user's.
    nonisolated(unsafe) public static var pasteboard: NSPasteboard = .general

    /// Text and SVG larger than this are not copied.
    public static let maxTextBytes = 32 * 1024 * 1024

    public static func copyText(_ text: String) {
        guard text.utf8.count <= maxTextBytes else { return }
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    /// SVG markup, as an SVG image for drawing apps and as text for editors.
    public static func copySVG(_ svg: String) {
        guard svg.utf8.count <= maxTextBytes, svg.hasPrefix("<svg") else { return }
        pasteboard.clearContents()
        pasteboard.setData(Data(svg.utf8), forType: NSPasteboard.PasteboardType(UTType.svg.identifier))
        pasteboard.setString(svg, forType: .string)
    }

    public static func copyImage(_ image: NSImage) {
        pasteboard.clearContents()
        pasteboard.writeObjects([image])
    }

    /// An image file the page shows, read again through the resource policy. Returns false if the
    /// source is not an allowed image inside the document's folder.
    @discardableResult
    public static func copyImageFile(src: String, content: WebDocumentContent) -> Bool {
        guard let path = resourcePath(fromSource: src),
              let file = ResourcePolicy.resolve(relativePath: path, root: content.resourceRoot,
                                                allowedTypes: content.resourceTypes),
              case .success(let data) = ViewerSchemeHandler.readRegularFile(file, maxBytes: content.maxResourceBytes)
        else { return false }
        let type = UTType(filenameExtension: file.pathExtension)
        pasteboard.clearContents()
        if let type { pasteboard.setData(data, forType: NSPasteboard.PasteboardType(type.identifier)) }
        // Apps that take only bitmaps also get a TIFF, unless the image is a drawing (SVG) or too
        // large to decode safely in the app: a small file can expand to gigabytes of pixels.
        if type?.conforms(to: .svg) != true, let tiff = boundedTIFF(data) {
            pasteboard.setData(tiff, forType: .tiff)
        }
        return true
    }

    /// Images with more pixels than this get no TIFF copy (100 megapixels, 400 MB decoded).
    nonisolated public static let maxPixels = 100_000_000

    /// A TIFF of the image's first frame, or nil if it is not a bitmap or has too many pixels.
    nonisolated static func boundedTIFF(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= maxPixels / height,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        return NSBitmapImageRep(cgImage: image).tiffRepresentation
    }

    /// The relative path in a `viewer://resource/...` URL, decoded; nil for any other URL.
    nonisolated public static func resourcePath(fromSource src: String) -> String? {
        let prefix = "\(ViewerSchemeHandler.scheme)://resource/"
        guard src.hasPrefix(prefix) else { return nil }
        var encoded = src.dropFirst(prefix.count)
        if let end = encoded.firstIndex(where: { $0 == "?" || $0 == "#" }) { encoded = encoded[..<end] }
        guard let path = encoded.removingPercentEncoding, !path.isEmpty else { return nil }
        return path
    }

    /// `file.md#slug`, or `[Heading](file.md#slug)` as a Markdown link. The file name is
    /// percent-encoded as a URL path, so names with spaces still work as links; `:` is encoded
    /// too, or `notes:v2.md` would read as a URL scheme.
    nonisolated public static func headingLink(fileURL: URL, slug: String, text: String, markdown: Bool) -> String {
        let name = fileURL.lastPathComponent
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "():"))) ?? ""
        let fragment = slug.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? slug
        let link = "\(name)#\(fragment)"
        guard markdown else { return link }
        // Escape what Markdown would read as markup in a link label: emphasis, code, brackets.
        let active = Set("\\`*_[]<>!&~")
        let label = String(text.flatMap { active.contains($0) ? ["\\", $0] : [$0] })
        return "[\(label)](\(link))"
    }
}
