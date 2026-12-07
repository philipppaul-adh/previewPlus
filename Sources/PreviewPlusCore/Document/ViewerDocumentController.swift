import AppKit
import os

/// Decides when the app quits (D7): once no document is open, no open is in progress, no Open
/// panel is up, no activity such as Make Default runs and no other window (an error alert) is
/// visible. AppKit's own rule, quit after the
/// last window closes, counts the Open panel as a window and quit the app the moment the panel
/// closed, before the chosen document could open.
@MainActor
public final class ViewerDocumentController: NSDocumentController {
    /// Opens that have started but not finished. The app must not quit while one runs.
    private(set) static var pendingOpens = 0
    /// Open panels on screen (at launch or from File > Open). Counted, not read from window
    /// visibility: the panel runs in a separate service, and its in-app stand-in window lingers
    /// for a moment after the panel closes.
    private(set) static var openPanels = 0
    private var startingPanel = false
    /// Work that must finish before the app quits, by name; see beginActivity.
    private static var activities: [String] = []
    /// The last reason logged for not quitting, so a reason is logged once, not every poll.
    private static var loggedBlocker: String?

    static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "previewPlus", category: "lifecycle")

    override public func openDocument(withContentsOf url: URL, display displayDocument: Bool,
                                      completionHandler: @escaping (NSDocument?, Bool, (any Error)?) -> Void) {
        Self.logger.notice("open requested: \(url.pathExtension, privacy: .public)")
        Self.pendingOpens += 1
        super.openDocument(withContentsOf: url, display: displayDocument) { document, alreadyOpen, error in
            Self.pendingOpens -= 1
            Self.logOutcome(url: url, error: error)
            completionHandler(document, alreadyOpen, error)
            // A failed open with nothing else on screen would leave a process with no windows.
            if error != nil { Self.terminateWhenIdle() }
        }
    }

    /// Window restoration and Versions reopen documents through here, not openDocument.
    override public func reopenDocument(for urlOrNil: URL?, withContentsOf contentsURL: URL, display displayDocument: Bool,
                                        completionHandler: @escaping (NSDocument?, Bool, (any Error)?) -> Void) {
        Self.pendingOpens += 1
        super.reopenDocument(for: urlOrNil, withContentsOf: contentsURL, display: displayDocument) { document, alreadyOpen, error in
            Self.pendingOpens -= 1
            Self.logOutcome(url: contentsURL, error: error)
            completionHandler(document, alreadyOpen, error)
            if error != nil { Self.terminateWhenIdle() }
        }
    }

    private static func logOutcome(url: URL, error: (any Error)?) {
        if let error = error as NSError? {
            logger.notice("open failed: \(url.pathExtension, privacy: .public) \(error.domain, privacy: .public) \(error.code)")
        } else {
            logger.notice("opened: \(url.pathExtension, privacy: .public)")
        }
    }

    // MARK: - Open panels

    override public func beginOpenPanel(completionHandler: @escaping ([URL]?) -> Void) {
        trackPanel(completionHandler) { super.beginOpenPanel(completionHandler: $0) }
    }

    override public func beginOpenPanel(_ openPanel: NSOpenPanel, forTypes inTypes: [String]?,
                                        completionHandler: @escaping (Int) -> Void) {
        // This variant reports a response code, not URLs; adapt it to the shared bookkeeping.
        trackPanel({ urls in completionHandler(urls == nil ? NSApplication.ModalResponse.cancel.rawValue
                                                           : NSApplication.ModalResponse.OK.rawValue) }) { done in
            super.beginOpenPanel(openPanel, forTypes: inTypes) { response in
                done(response == NSApplication.ModalResponse.OK.rawValue ? openPanel.urls : nil)
            }
        }
    }

    /// Counts a panel from start to completion. One variant may call the other inside AppKit;
    /// the nested call is not counted twice.
    private func trackPanel(_ completion: @escaping ([URL]?) -> Void, start: (@escaping ([URL]?) -> Void) -> Void) {
        if startingPanel { return start(completion) }
        startingPanel = true
        defer { startingPanel = false }
        Self.openPanels += 1
        Self.logger.notice("showing Open panel")
        start { urls in
            Self.openPanels -= 1
            completion(urls)
            // Cancelled (or nothing chosen) with no document open: nothing left to show.
            if urls?.isEmpty ?? true { Self.terminateWhenIdle() }
        }
    }

    // MARK: - Quitting

    /// What keeps the app from quitting, or nil when it is idle. Shown by pp-check on failure.
    public static func idleBlocker() -> String? {
        if !NSDocumentController.shared.documents.isEmpty {
            return "open documents: \(NSDocumentController.shared.documents.map { $0.displayName ?? "?" })"
        }
        if pendingOpens > 0 { return "pending opens: \(pendingOpens)" }
        if openPanels > 0 { return "Open panel" }
        if let activity = activities.first { return activity }
        if NSApp.modalWindow != nil { return "modal window" }
        // Only windows a person works with, such as an error alert or About. AppKit keeps other
        // windows of its own (menu bar, status items) that must not keep the app alive, and the
        // Open panel's stand-in window, which the counter above covers.
        let visible = NSApp.windows.filter { $0.isVisible && $0.canBecomeKey && !($0 is NSSavePanel) }
        if !visible.isEmpty { return "visible windows: \(visible.map { "\(Swift.type(of: $0)) '\($0.title)'" })" }
        return nil
    }

    /// Keeps the app running until the matching endActivity, for work that waits on another
    /// process, such as macOS's consent prompt while Make Default runs.
    public static func beginActivity(_ name: String) {
        activities.append(name)
    }

    /// Ends an activity and quits if nothing else keeps the app running.
    public static func endActivity(_ name: String) {
        if let index = activities.firstIndex(of: name) { activities.remove(at: index) }
        terminateWhenIdle()
    }

    /// Replaced by pp-check, which must not quit.
    nonisolated(unsafe) public static var terminate: @MainActor () -> Void = { NSApp.terminate(nil) }

    /// Quits once the app is idle. Checks again while a window such as an alert is still up; an
    /// open document, pending open or Open panel calls again itself when it finishes.
    public static func terminateWhenIdle() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            MainActor.assumeIsolated {
                guard let blocker = idleBlocker() else {
                    loggedBlocker = nil
                    logger.notice("idle: quitting")
                    return terminate()
                }
                // Logged at notice, so it persists: it explains an app left running with no window.
                // Only the kind of blocker is public; document names stay private.
                let kind = String(blocker.prefix { $0 != ":" })
                if kind != loggedBlocker {
                    loggedBlocker = kind
                    logger.notice("not quitting: \(kind, privacy: .public) (\(blocker, privacy: .private))")
                }
                if blocker.hasPrefix("visible windows") || blocker == "modal window" { terminateWhenIdle() }
            }
        }
    }
}
