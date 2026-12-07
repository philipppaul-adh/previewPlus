import AppKit
import os

/// Decides when the app quits (D7): once no document is open, no open is in progress and no window
/// (an Open panel, an error alert) is visible. AppKit's own rule, quit after the last window
/// closes, counts the Open panel as a window and quit the app the moment the panel closed, before
/// the chosen document could open.
@MainActor
public final class ViewerDocumentController: NSDocumentController {
    /// Opens that have started but not finished. The app must not quit while one runs.
    private(set) static var pendingOpens = 0

    override public func openDocument(withContentsOf url: URL, display displayDocument: Bool,
                               completionHandler: @escaping (NSDocument?, Bool, (any Error)?) -> Void) {
        Self.pendingOpens += 1
        super.openDocument(withContentsOf: url, display: displayDocument) { document, alreadyOpen, error in
            Self.pendingOpens -= 1
            completionHandler(document, alreadyOpen, error)
            // A failed open with nothing else on screen would leave a process with no windows.
            if error != nil { Self.terminateWhenIdle() }
        }
    }

    /// What keeps the app from quitting, or nil when it is idle. Shown by pp-check on failure.
    public static func idleBlocker() -> String? {
        if !NSDocumentController.shared.documents.isEmpty {
            return "open documents: \(NSDocumentController.shared.documents.map { $0.displayName ?? "?" })"
        }
        if pendingOpens > 0 { return "pending opens: \(pendingOpens)" }
        if NSApp.modalWindow != nil { return "modal window" }
        // Only windows a person works with: document windows, the Open panel, alerts. AppKit keeps
        // other windows of its own (menu bar, status items) that must not keep the app alive.
        let visible = NSApp.windows.filter { $0.isVisible && $0.canBecomeKey }
        if !visible.isEmpty { return "visible windows: \(visible.map { "\(Swift.type(of: $0)) '\($0.title)'" })" }
        return nil
    }

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "previewPlus", category: "lifecycle")

    /// Replaced by pp-check, which must not quit.
    nonisolated(unsafe) public static var terminate: @MainActor () -> Void = { NSApp.terminate(nil) }

    /// Quits once the app is idle: no document, no pending open, no visible window. Checks again
    /// while a window such as an alert is still up.
    static func terminateWhenIdle() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            MainActor.assumeIsolated {
                guard let blocker = idleBlocker() else { return terminate() }
                logger.info("not quitting: \(blocker, privacy: .public)")
                // An open document or a pending open will call again when it closes or fails;
                // a window such as an alert or the Open panel has to be waited out.
                if blocker.hasPrefix("visible windows") || blocker == "modal window" { terminateWhenIdle() }
            }
        }
    }
}
