import AppKit

/// One window per document (R5). Picks the renderer by content type and wires the file watcher.
@MainActor
final class DocumentWindowController: NSWindowController, NSWindowDelegate {
    private var renderer: (any DocumentRenderer)?
    private var watcher: FileWatcher?
    /// Set once the window moves or resizes after placement. A window still where place() put
    /// it must not save its frame: a cascaded one would shift the remembered frame one step.
    private var userPlaced = false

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
        // AppKit lets only one open window own an autosave name and cascades from a fixed point,
        // so a second window landed at the main screen's default spot, often on another display.
        // Place windows ourselves instead.
        shouldCascadeWindows = false
        Self.place(window)
        // Only after placing: placement moves the window, and windowDidMove would save the
        // cascaded frame, so the remembered frame crept one cascade step per session.
        window.delegate = self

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
        // Only a frame the user chose; one placed by cascading would creep the remembered frame.
        if userPlaced { window?.saveFrame(usingName: Self.frameName) }
        watcher?.stop()
        watcher = nil
        // D7: closing the last document quits the app.
        ViewerDocumentController.terminateWhenIdle()
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        userPlaced = true
        window?.saveFrame(usingName: Self.frameName)
    }

    /// Also the zoom button and other resizes without a live resize; saved on close.
    func windowDidResize(_ notification: Notification) {
        userPlaced = true
    }

    func windowDidMove(_ notification: Notification) {
        userPlaced = true
        window?.saveFrame(usingName: Self.frameName)
    }

    // MARK: - Placement

    static let frameName = "PPDocumentWindow"

    /// A new window cascades from the frontmost document window, on its screen and at its size.
    /// With none open, it takes the frame of the last window used (or centres on first launch).
    static func place(_ window: NSWindow) {
        let front = NSApp.orderedWindows.first { other in
            other !== window && other.isVisible && other.windowController is DocumentWindowController
        }
        if let front {
            window.setFrame(front.frame, display: false)
            let topLeft = NSPoint(x: front.frame.minX, y: front.frame.maxY)
            window.setFrameTopLeftPoint(window.cascadeTopLeft(from: topLeft))
            // When the cascade runs off the screen, start again at the screen's top-left corner.
            if let visible = front.screen?.visibleFrame, !visible.contains(window.frame) {
                window.setFrameTopLeftPoint(NSPoint(x: visible.minX + 20, y: visible.maxY - 20))
            }
        } else if !window.setFrameUsingName(frameName) {
            window.center()
        }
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
