import AppKit

/// Decides when the app quits (D7): once no document is open, no open is in progress and no window
/// (an Open panel, an error alert) is visible. AppKit's own rule, quit after the last window
/// closes, counts the Open panel as a window and quit the app the moment the panel closed, before
/// the chosen document could open.
@MainActor
final class ViewerDocumentController: NSDocumentController {
    /// Opens that have started but not finished. The app must not quit while one runs.
    private(set) static var pendingOpens = 0

    override func openDocument(withContentsOf url: URL, display displayDocument: Bool,
                               completionHandler: @escaping (NSDocument?, Bool, (any Error)?) -> Void) {
        Self.pendingOpens += 1
        super.openDocument(withContentsOf: url, display: displayDocument) { document, alreadyOpen, error in
            Self.pendingOpens -= 1
            completionHandler(document, alreadyOpen, error)
            // A failed open with nothing else on screen would leave a process with no windows.
            if error != nil { Self.terminateWhenIdle() }
        }
    }

    /// Quits once the app is idle: no document, no pending open, no visible window. Checks again
    /// while a window such as an alert is still up.
    static func terminateWhenIdle() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            MainActor.assumeIsolated {
                guard NSDocumentController.shared.documents.isEmpty, pendingOpens == 0 else { return }
                if NSApp.windows.contains(where: { $0.isVisible }) || NSApp.modalWindow != nil {
                    return terminateWhenIdle()
                }
                NSApp.terminate(nil)
            }
        }
    }
}
