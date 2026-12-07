import AppKit

/// Builds the menu bar in code (no nib). There is no Save, Duplicate, Rename or Revert: the app
/// never writes (R4).
@MainActor
enum MainMenu {
    static func build(appDelegate: AppDelegate) -> NSMenu {
        let name = DefaultAppHandler.appName
        let main = NSMenu()

        // App
        let app = submenu(main, title: name)
        app.addItem(withTitle: "About \(name)", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        for (index, renderer) in RendererRegistry.all.enumerated() {
            let item = app.addItem(withTitle: "Make \(name) the Default for \(renderer.formatName)…",
                                   action: #selector(AppDelegate.makeDefaultApp(_:)), keyEquivalent: "")
            item.target = appDelegate
            item.tag = index
        }
        app.addItem(.separator())
        let services = NSMenu()
        app.addItem(withTitle: "Services", action: nil, keyEquivalent: "").submenu = services
        NSApp.servicesMenu = services
        app.addItem(.separator())
        app.addItem(withTitle: "Hide \(name)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
            .keyEquivalentModifierMask = [.command, .option]
        app.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Quit \(name)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        // File
        let file = submenu(main, title: "File")
        file.addItem(withTitle: "Open…", action: #selector(NSDocumentController.openDocument(_:)), keyEquivalent: "o")
        // AppKit inserts File > Open Recent by itself in document-based apps.
        file.addItem(.separator())
        file.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        // Edit
        let edit = submenu(main, title: "Edit")
        // Undo, Cut, Paste and Delete only apply to the find field; the document stays read-only.
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Delete", action: #selector(NSText.delete(_:)), keyEquivalent: "")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        let find = NSMenu(title: "Find")
        edit.addItem(withTitle: "Find", action: nil, keyEquivalent: "").submenu = find
        find.addItem(withTitle: "Find…", action: #selector(ViewerActions.viewerShowFind(_:)), keyEquivalent: "f")
        find.addItem(withTitle: "Find Next", action: #selector(ViewerActions.viewerFindNext(_:)), keyEquivalent: "g")
        find.addItem(withTitle: "Find Previous", action: #selector(ViewerActions.viewerFindPrevious(_:)), keyEquivalent: "G")

        // View
        let view = submenu(main, title: "View")
        view.addItem(withTitle: "Actual Size", action: #selector(ViewerActions.viewerActualSize(_:)), keyEquivalent: "0")
        view.addItem(withTitle: "Zoom In", action: #selector(ViewerActions.viewerZoomIn(_:)), keyEquivalent: "+")
        // Cmd = also zooms in, as in Safari, since + needs Shift on most layouts.
        let zoomInAlt = view.addItem(withTitle: "Zoom In", action: #selector(ViewerActions.viewerZoomIn(_:)), keyEquivalent: "=")
        zoomInAlt.isAlternate = true
        zoomInAlt.isHidden = true
        zoomInAlt.allowsKeyEquivalentWhenHidden = true
        view.addItem(withTitle: "Zoom Out", action: #selector(ViewerActions.viewerZoomOut(_:)), keyEquivalent: "-")
        view.addItem(.separator())
        // Content normally sits in a capped, centred column; this lets it use the whole window.
        view.addItem(withTitle: "Show Table of Contents", action: #selector(ViewerActions.viewerToggleTableOfContents(_:)), keyEquivalent: "s")
            .keyEquivalentModifierMask = [.command, .control]
        view.addItem(withTitle: "Use Full Width", action: #selector(ViewerActions.viewerToggleFullWidth(_:)), keyEquivalent: "L")
        let appearance = NSMenu(title: "Appearance")
        for (index, mode) in AppAppearance.allCases.enumerated() {
            let item = appearance.addItem(withTitle: mode.title, action: #selector(AppDelegate.setAppearance(_:)), keyEquivalent: "")
            item.target = appDelegate
            item.tag = index
        }
        view.addItem(withTitle: "Appearance", action: nil, keyEquivalent: "").submenu = appearance
        view.addItem(.separator())
        view.addItem(withTitle: "Enter Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
            .keyEquivalentModifierMask = [.command, .control]

        // Window
        let window = submenu(main, title: "Window")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        window.addItem(.separator())
        window.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        NSApp.windowsMenu = window

        // Help
        let help = submenu(main, title: "Help")
        NSApp.helpMenu = help

        return main
    }

    private static func submenu(_ parent: NSMenu, title: String) -> NSMenu {
        let menu = NSMenu(title: title)
        parent.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = menu
        return menu
    }
}
