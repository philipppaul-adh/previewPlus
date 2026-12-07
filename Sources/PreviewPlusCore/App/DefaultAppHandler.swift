import AppKit
import UniformTypeIdentifiers
import os

/// "Make Default App" (R3). Changes the default only after the user picks the menu item and
/// confirms, never on its own. Nothing else in the app calls a Launch Services setter.
@MainActor
enum DefaultAppHandler {
    static var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "previewPlus"
    }

    /// True while a change runs (the user may sit at macOS's own consent prompt). The menu item
    /// stays disabled meanwhile, so the action cannot start twice.
    private(set) static var inProgress = false

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "previewPlus", category: "default-app")

    /// Every type the action must pin: the renderer's content types, plus the type the system
    /// gives each extension those do not cover. macOS gives .mdown, .mkd and .mkdn dynamic types
    /// that do not conform to net.daringfireball.markdown, so a content-type default misses them.
    nonisolated static func defaultTypes(for renderer: any DocumentRenderer.Type) -> [UTType] {
        var types = renderer.contentTypes
        for ext in renderer.fileExtensions {
            guard let type = UTType(filenameExtension: ext),
                  !types.contains(where: { type.conforms(to: $0) })
            else { continue }
            types.append(type)
        }
        return types
    }

    /// "a file ending in .md, .markdown, …" for the confirmation text.
    nonisolated static func extensionList(for renderer: any DocumentRenderer.Type) -> String {
        renderer.fileExtensions.map { ".\($0)" }.joined(separator: ", ")
    }

    static func isDefault(for renderer: any DocumentRenderer.Type) -> Bool {
        guard let id = Bundle.main.bundleIdentifier else { return false }
        // Compare bundle ids, not paths: Launch Services stores the id, and a copy started from
        // the build folder must still see the state of the installed one.
        return defaultTypes(for: renderer).allSatisfy { type in
            NSWorkspace.shared.urlForApplication(toOpen: type).flatMap { Bundle(url: $0)?.bundleIdentifier } == id
        }
    }

    /// The default must point at the installed copy (scripts/install.sh), not at a build folder
    /// or a disk image that goes away.
    nonisolated static func isInstalledLocation(_ url: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let path = url.standardizedFileURL.resolvingSymlinksInPath().path
        let roots = ["/Applications/", home.standardizedFileURL.resolvingSymlinksInPath().path + "/Applications/"]
        return roots.contains { path.hasPrefix($0) }
    }

    static func confirmAndMakeDefault(for renderer: any DocumentRenderer.Type) {
        let app = Bundle.main.bundleURL
        guard isInstalledLocation(app) else {
            let alert = NSAlert()
            alert.messageText = "Install \(appName) before making it the default app."
            alert.informativeText = "This copy runs from \(app.deletingLastPathComponent().path). Install it with scripts/install.sh, then use the installed copy in Applications."
            alert.runModal()
            return
        }
        let alert = NSAlert()
        alert.messageText = "Make \(appName) the default app for \(renderer.formatName) files?"
        alert.informativeText = "Double-clicking a file ending in \(extensionList(for: renderer)) will then open it in \(appName). macOS may ask you to confirm, once per file type. You can change this later in Finder's Get Info window."
        alert.addButton(withTitle: "Make Default")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        inProgress = true
        // D7: closing the last window or the Open panel while macOS asks must not quit the app
        // halfway through the types.
        let activity = "setting the default app"
        ViewerDocumentController.beginActivity(activity)
        Task {
            defer {
                inProgress = false
                ViewerDocumentController.endActivity(activity)
            }
            let types = defaultTypes(for: renderer)
            let outcome = await makeDefault(types, app: app) { app, type in
                try await NSWorkspace.shared.setDefaultApplication(at: app, toOpen: type)
            }
            for (type, error) in outcome.failures {
                let error = error as NSError
                logger.notice("setting default for \(type.identifier, privacy: .public) failed: \(error.domain, privacy: .public) \(error.code)")
            }
            if let text = failureText(outcome.failures, tried: types.count, renderer: renderer, appName: appName) {
                let failure = NSAlert()
                failure.messageText = text.message
                failure.informativeText = text.details
                failure.runModal()
            }
        }
    }

    struct Outcome {
        var set: [UTType] = []
        var failures: [(UTType, any Error)] = []
        var cancelled = false
    }

    /// Pins each type in turn. A failure does not stop the others; a decline at macOS's prompt
    /// stops the whole action, since the user said no.
    static func makeDefault(_ types: [UTType], app: URL,
                            setter: (URL, UTType) async throws -> Void) async -> Outcome {
        var outcome = Outcome()
        for type in types {
            do {
                try await setter(app, type)
                outcome.set.append(type)
            } catch where isCancellation(error) {
                outcome.cancelled = true
                break
            } catch {
                outcome.failures.append((type, error))
            }
        }
        return outcome
    }

    nonisolated static func isCancellation(_ error: any Error) -> Bool {
        let error = error as NSError
        return (error.domain == NSCocoaErrorDomain && error.code == NSUserCancelledError)
            || (error.domain == NSOSStatusErrorDomain && error.code == -128) // userCanceledErr
    }

    /// The alert for failed types, with each reason; nil when nothing failed.
    nonisolated static func failureText(_ failures: [(UTType, any Error)], tried: Int,
                                        renderer: any DocumentRenderer.Type,
                                        appName: String) -> (message: String, details: String)? {
        guard !failures.isEmpty else { return nil }
        let lines = failures.map { type, error in
            let name = type.preferredFilenameExtension.map { ".\($0)" } ?? type.identifier
            return "\(name): \(error.localizedDescription)"
        }
        let which = failures.count < tried ? "some" : "any"
        return ("Could not make \(appName) the default app for \(which) \(renderer.formatName) files.",
                lines.joined(separator: "\n"))
    }
}
