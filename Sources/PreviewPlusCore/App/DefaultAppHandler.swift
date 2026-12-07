import AppKit
import UniformTypeIdentifiers

/// "Make Default App" (R3). Changes the default only after the user picks the menu item and
/// confirms, never on its own.
@MainActor
enum DefaultAppHandler {
    static var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "previewPlus"
    }

    static func isDefault(for renderer: any DocumentRenderer.Type) -> Bool {
        renderer.contentTypes.allSatisfy { type in
            NSWorkspace.shared.urlForApplication(toOpen: type)?.standardizedFileURL
                == Bundle.main.bundleURL.standardizedFileURL
        }
    }

    static func confirmAndMakeDefault(for renderer: any DocumentRenderer.Type) {
        let alert = NSAlert()
        alert.messageText = "Make \(appName) the default app for \(renderer.formatName) files?"
        alert.informativeText = "Double-clicking a \(renderer.formatName) file in Finder will then open it in \(appName). You can change this later in Finder's Get Info window."
        alert.addButton(withTitle: "Make Default")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        Task {
            do {
                for type in renderer.contentTypes {
                    try await NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen: type)
                }
            } catch {
                let failure = NSAlert(error: error)
                failure.messageText = "Could not make \(appName) the default app for \(renderer.formatName) files."
                failure.runModal()
            }
        }
    }
}
