import AppKit

/// One window per document (R5). Picks the renderer by content type and wires the file watcher.
@MainActor
final class DocumentWindowController: NSWindowController, NSWindowDelegate {
    private var renderer: (any DocumentRenderer)?
    private var watcher: FileWatcher?

    init(document: ViewerDocument) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 880, height: 960),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: true
        )
        window.minSize = NSSize(width: 360, height: 240)
        window.tabbingMode = .automatic
        window.tabbingIdentifier = "previewPlus.document"
        window.isRestorable = false
        window.backgroundColor = .textBackgroundColor
        super.init(window: window)
        window.delegate = self
        shouldCascadeWindows = true
        windowFrameAutosaveName = "PPDocumentWindow"

        guard let url = document.fileURL else { return }
        do {
            let type = RendererRegistry.rendererType(forTypeName: document.fileType ?? "")
                ?? RendererRegistry.rendererType(forFile: url)
            guard let type else { throw CocoaError(.fileReadUnsupportedScheme) }
            let renderer = type.init()
            window.contentView = try renderer.makeView(for: url)
            self.renderer = renderer
            let watcher = FileWatcher(
                currentURL: { [weak document] in document?.fileURL },
                onChange: { [weak renderer, weak document] in
                    if let url = document?.fileURL { renderer?.reload(fileURL: url) }
                }
            )
            watcher.start()
            self.watcher = watcher
        } catch {
            window.contentView = ErrorView(message: error.localizedDescription)
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func windowWillClose(_ notification: Notification) {
        watcher?.stop()
        watcher = nil
    }
}

/// Shown in place of the document when it cannot be displayed.
@MainActor
final class ErrorView: NSView {
    init(message: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
        let label = NSTextField(wrappingLabelWithString: message)
        label.alignment = .center
        label.textColor = .secondaryLabelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -40),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}
