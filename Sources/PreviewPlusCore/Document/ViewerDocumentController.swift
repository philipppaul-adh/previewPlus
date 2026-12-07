import AppKit

/// Adds one rule to the standard controller: if opening fails and nothing else is open, the app
/// quits once the error has been dismissed (D7). Without this a failed launch-time open would leave
/// a process with no windows running.
@MainActor
final class ViewerDocumentController: NSDocumentController {
    override func openDocument(withContentsOf url: URL, display displayDocument: Bool,
                               completionHandler: @escaping (NSDocument?, Bool, (any Error)?) -> Void) {
        super.openDocument(withContentsOf: url, display: displayDocument) { document, alreadyOpen, error in
            completionHandler(document, alreadyOpen, error)
            if error != nil { Self.terminateWhenIdle() }
        }
    }

    /// Quits once no document is open and no window (such as an error alert) is visible.
    static func terminateWhenIdle() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            MainActor.assumeIsolated {
                guard NSDocumentController.shared.documents.isEmpty else { return }
                if NSApp.windows.contains(where: { $0.isVisible }) || NSApp.modalWindow != nil {
                    return terminateWhenIdle()
                }
                NSApp.terminate(nil)
            }
        }
    }
}
