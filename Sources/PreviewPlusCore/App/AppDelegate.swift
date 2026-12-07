import AppKit

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var openPanelShowing = false

    public func applicationWillFinishLaunching(_ notification: Notification) {
        // The first controller created becomes NSDocumentController.shared. It must exist before
        // open-document events arrive.
        _ = ViewerDocumentController()
        AppAppearance.apply()
        NSApp.mainMenu = MainMenu.build(appDelegate: self)
    }

    /// D7 (quit when nothing is open) is handled by ViewerDocumentController.terminateWhenIdle.
    /// AppKit's rule would also fire when the Open panel closes, before the chosen file opens.
    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Launched (or re-activated) without a file: a viewer has no "Untitled", so show Open instead.
    public func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        !openPanelShowing  // a Dock click while the panel is up must not open a second one
    }

    public func applicationOpenUntitledFile(_ sender: NSApplication) -> Bool {
        let controller = NSDocumentController.shared
        openPanelShowing = true
        controller.beginOpenPanel { [weak self] urls in
            self?.openPanelShowing = false
            // A cancelled panel is handled by ViewerDocumentController, which quits if idle (D7).
            guard let urls, !urls.isEmpty else { return }
            for url in urls {
                controller.openDocument(withContentsOf: url, display: true) { _, _, error in
                    if let error { NSApp.presentError(error) }
                }
            }
        }
        return true
    }

    public func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    @objc func makeDefaultApp(_ sender: NSMenuItem) {
        guard RendererRegistry.all.indices.contains(sender.tag) else { return }
        DefaultAppHandler.confirmAndMakeDefault(for: RendererRegistry.all[sender.tag])
    }

    /// View > Appearance; the item's tag is the index in AppAppearance.allCases.
    @objc func setAppearance(_ sender: NSMenuItem) {
        guard AppAppearance.allCases.indices.contains(sender.tag) else { return }
        AppAppearance.set(AppAppearance.allCases[sender.tag])
    }

    public func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(setAppearance(_:)) {
            menuItem.state = AppAppearance.allCases.firstIndex(of: AppAppearance.current) == menuItem.tag ? .on : .off
            return true
        }
        if menuItem.action == #selector(makeDefaultApp(_:)), RendererRegistry.all.indices.contains(menuItem.tag) {
            let isDefault = DefaultAppHandler.isDefault(for: RendererRegistry.all[menuItem.tag])
            menuItem.state = isDefault ? .on : .off
            return !isDefault && !DefaultAppHandler.inProgress
        }
        return true
    }
}

/// Entry point used by the thin app target.
@MainActor
public func runPreviewPlus() -> Never {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    app.run()
    exit(0)
}
