import AppKit

/// Decides where a clicked link goes (R12, R21). The web view itself never navigates away.
@MainActor
public enum LinkRouter {
    public enum Destination: Equatable {
        /// Open in the default browser or mail client.
        case external(URL)
        /// A local file this app can show: open it in a new window.
        case document(URL)
        /// A local file this app cannot show: reveal it in Finder, never run it.
        case reveal(URL)
        /// Handled inside the page, or not allowed.
        case ignore
    }

    static let externalSchemes: Set<String> = ["http", "https", "mailto"]

    /// Resolves the raw `href` of a link in the document at `documentURL`.
    public static func destination(forHref href: String, documentURL: URL) -> Destination {
        let trimmed = href.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.hasPrefix("#") { return .ignore }

        if let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() {
            return externalSchemes.contains(scheme) ? .external(url) : .ignore
        }

        // Relative link: resolve against the document's folder, dropping any fragment.
        let withoutFragment = String(trimmed.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)[0])
        guard !withoutFragment.isEmpty,
              let resolved = URL(string: withoutFragment, relativeTo: documentURL)?.absoluteURL,
              resolved.isFileURL
        else { return .ignore }
        let file = resolved.standardizedFileURL

        guard FileManager.default.fileExists(atPath: file.path) else { return .ignore }
        return RendererRegistry.rendererType(forFile: file) != nil ? .document(file) : .reveal(file)
    }

    /// Carries out a destination. pp-check replaces it to see where a link goes without opening it.
    nonisolated(unsafe) public static var opener: @MainActor (Destination) -> Void = { perform($0) }

    public static func open(_ destination: Destination) {
        opener(destination)
    }

    static func perform(_ destination: Destination) {
        switch destination {
        case .external(let url):
            NSWorkspace.shared.open(url)
        case .document(let url):
            NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, error in
                if let error { NSApp.presentError(error) }
            }
        case .reveal(let url):
            NSWorkspace.shared.activateFileViewerSelecting([url])
        case .ignore:
            break
        }
    }
}
