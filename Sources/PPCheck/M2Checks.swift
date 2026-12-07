// Checks for milestone M2 (docs/intend.md §9): R1 to R5 through the real document controller.
// pp-check embeds the app's Info.plist (Package.swift), so AppKit maps files to document types
// exactly as the app does.
import AppKit
import CryptoKit
import Darwin
import PreviewPlusCore
import UniformTypeIdentifiers

extension Checks {
    /// Opens a file the way Finder, the Dock, `open -a` and File > Open all end up doing.
    func openThroughController(_ url: URL) async -> (document: NSDocument?, alreadyOpen: Bool, error: (any Error)?) {
        var result: (NSDocument?, Bool, (any Error)?)?
        NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { document, alreadyOpen, error in
            result = (document, alreadyOpen, error)
        }
        _ = await wait(until: { result != nil })
        guard let result else { return (nil, false, CocoaError(.fileReadUnknown)) }
        for controller in result.0?.windowControllers ?? [] { controller.window?.alphaValue = 0 }
        return result
    }

    func webView(of document: NSDocument) -> ViewerWebView? {
        document.windowControllers.first?.window?.contentView as? ViewerWebView
    }

    func waitForFirstRender(_ document: NSDocument) async -> Bool {
        await wait(until: { self.webView(of: document).map { !$0.webView.isHidden } ?? false })
    }

    func closeAll() async {
        for document in NSDocumentController.shared.documents { document.close() }
        _ = await wait(until: { NSDocumentController.shared.documents.isEmpty }, timeout: 3)
    }

    func m2Checks() async throws {
        // Closing documents here must not quit pp-check (D7 is checked later, on its own).
        ViewerDocumentController.terminate = {}
        try await openingChecks()
        try await windowChecks()
        try await readOnlyChecks()
        await reopenFailureCheck()
        try await quitBlockerChecks()
    }

    // MARK: R1, R2

    func openingChecks() async throws {
        print("M2: opening files through the document controller (R1, R2)")
        let controller = NSDocumentController.shared
        for ext in MarkdownRenderer.fileExtensions {
            let file = try tempFile("sample.\(ext)", "# Heading \(ext)\n\ntext\n")
            let type = (try? controller.typeForContents(of: file)) ?? "?"
            let opened = await openThroughController(file)
            let rendered = if let document = opened.document { await waitForFirstRender(document) } else { false }
            let text = if let view = opened.document.flatMap(webView(of:)) { await pageText(view) } else { "" }
            expect(opened.error == nil && opened.document is ViewerDocument && rendered && text.contains("Heading \(ext)"),
                   ".\(ext) opens in a rendered window (type \(type))" + (opened.error.map { ": \($0.localizedDescription)" } ?? ""))
        }

        let file = try tempFile("again.md", "# Again\n")
        let first = await openThroughController(file)
        let count = controller.documents.count
        let second = await openThroughController(file)
        expect(second.alreadyOpen && second.document === first.document && controller.documents.count == count
               && first.document?.windowControllers.count == 1,
               "opening an open file again brings back its window instead of a second one")

        var quit = false
        ViewerDocumentController.terminate = { quit = true }
        let dir = try tempFile("placeholder", "").deletingLastPathComponent()
        let folder = dir.appendingPathComponent("folder.md")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let locked = dir.appendingPathComponent("no-access.md")
        try Data("# secret\n".utf8).write(to: locked)
        chmod(locked.path, 0)
        defer { chmod(locked.path, 0o644) }
        let cases: [(String, URL)] = [
            ("a plain-text file", try tempFile("notes.txt", "text")),
            ("a folder named folder.md", folder),
            ("a missing file", dir.appendingPathComponent("missing.md")),
            ("an unreadable file", locked),
        ]
        for (name, url) in cases {
            let result = await openThroughController(url)
            expect(result.error != nil && result.document == nil, "\(name) is refused with an error")
        }
        let denied = await openThroughController(locked)
        expect((denied.error as? CocoaError)?.code == .fileReadNoPermission,
               "an unreadable file reports missing permission (\((denied.error as NSError?)?.code ?? 0))")
        try? await Task.sleep(for: .milliseconds(800))
        expect(!quit, "a refused file does not quit the app while documents are open")
        ViewerDocumentController.terminate = {}
        await closeAll()
    }

    // MARK: R5

    func windowChecks() async throws {
        print("M2: windows, tabs and Open Recent (R5)")
        let controller = NSDocumentController.shared
        let fileA = try tempFile("first.md", "# First\n")
        let fileB = try tempFile("second.md", "# Second\n")
        guard let docA = await openThroughController(fileA).document,
              let windowA = docA.windowControllers.first?.window
        else { return expect(false, "first window opens") }

        expect(docA.windowControllers.count == 1, "one window per document")
        expect(windowA.title == "first.md" && windowA.representedURL?.standardizedFileURL == fileA.standardizedFileURL,
               "the window shows the file's name and proxy icon ('\(windowA.title)')")
        expect(windowA.tabbingMode == .automatic && windowA.tabbingIdentifier == "previewPlus.document",
               "document windows join native tabs")
        if controller.maximumRecentDocumentCount > 0 {
            expect(controller.recentDocumentURLs.contains { $0.standardizedFileURL == fileA.standardizedFileURL },
                   "the opened file is in Open Recent")
        } else {
            print("  skip Open Recent: Recent items is set to None in System Settings")
        }

        // The remembered frame must belong to the window the user placed, not a cascaded one.
        let visible = NSScreen.main!.visibleFrame
        windowA.setFrame(NSRect(x: visible.minX + 120, y: visible.maxY - 620, width: 720, height: 520), display: false)
        windowA.saveFrame(usingName: "PPDocumentWindow")
        let saved = UserDefaults.standard.string(forKey: "NSWindow Frame PPDocumentWindow")
        guard let docB = await openThroughController(fileB).document,
              let windowB = docB.windowControllers.first?.window
        else { return expect(false, "second window opens") }
        expect(UserDefaults.standard.string(forKey: "NSWindow Frame PPDocumentWindow") == saved,
               "opening a cascaded window keeps the remembered frame")

        windowA.addTabbedWindow(windowB, ordered: .above)
        expect(windowA.tabbedWindows?.count == 2, "two document windows merge into one tabbed window")
        windowB.moveTabToNewWindow(nil)
        await closeAll()

        // Closing the first window and then the cascaded one must not save the cascaded frame.
        let fileC = try tempFile("third.md", "# Third\n")
        let fileD = try tempFile("fourth.md", "# Fourth\n")
        let remembered = UserDefaults.standard.string(forKey: "NSWindow Frame PPDocumentWindow")
        guard let docC = await openThroughController(fileC).document,
              let docD = await openThroughController(fileD).document
        else { return expect(false, "two more windows open") }
        docC.close()
        docD.close()
        expect(UserDefaults.standard.string(forKey: "NSWindow Frame PPDocumentWindow") == remembered,
               "closing windows oldest first keeps the remembered frame")
        // A window the user moved is remembered.
        guard let docE = await openThroughController(fileD).document,
              let windowE = docE.windowControllers.first?.window
        else { return expect(false, "a window opens again") }
        windowE.setFrameOrigin(NSPoint(x: windowE.frame.minX + 40, y: windowE.frame.minY - 40))
        let moved = windowE.frame
        docE.close()
        let restored = NSWindow(contentRect: .zero, styleMask: [.titled, .resizable], backing: .buffered, defer: true)
        _ = restored.setFrameUsingName("PPDocumentWindow")
        expect(restored.frame == moved, "the frame of a window the user moved is remembered (\(restored.frame) vs \(moved))")
        await closeAll()
    }

    // MARK: R4

    struct FileState: Equatable {
        var sha256: String
        var mtime: Int
        var ctime: Int
        var inode: UInt64
        var mode: UInt16
        var flags: UInt32
        var xattrs: [String: Data]
        var folder: [String]
    }

    /// Everything about a file the app could change. com.apple.lastuseddate#PS is left out:
    /// macOS sets it when a file is opened through Launch Services or noted as recent, whoever
    /// opens it. ctime follows xattr changes, so it is compared only when that one did not change.
    func fileState(_ url: URL) -> FileState {
        var info = stat()
        lstat(url.path, &info)
        let data = (try? Data(contentsOf: url)) ?? Data()
        var xattrs: [String: Data] = [:]
        let size = listxattr(url.path, nil, 0, XATTR_NOFOLLOW)
        if size > 0 {
            var names = [CChar](repeating: 0, count: size)
            listxattr(url.path, &names, size, XATTR_NOFOLLOW)
            for name in names.split(separator: 0).map({ String(cString: Array($0) + [0]) }) {
                let length = getxattr(url.path, name, nil, 0, 0, XATTR_NOFOLLOW)
                var value = [UInt8](repeating: 0, count: max(length, 0))
                if length > 0 { getxattr(url.path, name, &value, length, 0, XATTR_NOFOLLOW) }
                xattrs[name] = Data(value)
            }
        }
        let folder = (try? FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path))?.sorted() ?? []
        return FileState(
            sha256: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(),
            mtime: info.st_mtimespec.tv_sec * 1_000_000_000 + info.st_mtimespec.tv_nsec,
            ctime: info.st_ctimespec.tv_sec * 1_000_000_000 + info.st_ctimespec.tv_nsec,
            inode: info.st_ino, mode: info.st_mode, flags: info.st_flags, xattrs: xattrs, folder: folder)
    }

    func unchanged(_ before: FileState, _ after: FileState) -> (Bool, String) {
        var a = before, b = after
        let lastUsed = "com.apple.lastuseddate#PS"
        let lastUsedChanged = a.xattrs[lastUsed] != b.xattrs[lastUsed]
        a.xattrs[lastUsed] = nil
        b.xattrs[lastUsed] = nil
        if lastUsedChanged { a.ctime = 0; b.ctime = 0 }
        if a == b { return (true, "") }
        var diff: [String] = []
        if a.sha256 != b.sha256 { diff.append("content") }
        if a.mtime != b.mtime { diff.append("mtime") }
        if a.ctime != b.ctime { diff.append("ctime") }
        if a.inode != b.inode { diff.append("inode") }
        if a.mode != b.mode { diff.append("mode") }
        if a.flags != b.flags { diff.append("flags") }
        if a.xattrs != b.xattrs { diff.append("xattrs \(Set(a.xattrs.keys).symmetricDifference(b.xattrs.keys))") }
        if a.folder != b.folder { diff.append("folder \(Set(a.folder).symmetricDifference(b.folder))") }
        return (false, diff.joined(separator: ", "))
    }

    /// Open flags of this process's descriptors on `path` (from the kernel's file table).
    func openFlags(on path: String) -> [Int32] {
        let target = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        let size = proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, nil, 0)
        guard size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<proc_fdinfo>.stride
        var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: count)
        let filled = proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, &fds, size)
        var flags: [Int32] = []
        for fd in fds.prefix(Int(filled) / MemoryLayout<proc_fdinfo>.stride) where fd.proc_fdtype == UInt32(PROX_FDTYPE_VNODE) {
            var info = vnode_fdinfowithpath()
            let got = proc_pidfdinfo(getpid(), fd.proc_fd, PROC_PIDFDVNODEPATHINFO, &info,
                                     Int32(MemoryLayout<vnode_fdinfowithpath>.size))
            guard got > 0 else { continue }
            let fdPath = withUnsafeBytes(of: info.pvip.vip_path) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
            if URL(fileURLWithPath: fdPath).resolvingSymlinksInPath().path == target {
                flags.append(Int32(bitPattern: info.pfi.fi_openflags))
            }
        }
        return flags
    }

    func readOnlyChecks() async throws {
        print("M2: the opened file is never written, renamed or locked (R4)")
        let file = try tempFile("readonly.md", "# Read only\n\nfirst\n")
        try? await Task.sleep(for: .milliseconds(1200)) // let the system finish its own writes (provenance)
        var baseline = fileState(file)

        guard let document = await openThroughController(file).document else { return expect(false, "file opens") }
        _ = await waitForFirstRender(document)
        try? await Task.sleep(for: .milliseconds(500))
        var (same, diff) = unchanged(baseline, fileState(file))
        expect(same, "opening and rendering leave the file unchanged" + (same ? "" : " (\(diff))"))

        let flags = openFlags(on: file.path)
        expect(!flags.isEmpty && flags.allSatisfy { $0 & O_EVTONLY != 0 },
               "the file watcher holds the file for events only (O_EVTONLY), never for reading or writing")

        // A change on disk makes the app reload, which must not write either.
        let handle = try FileHandle(forWritingTo: file)
        handle.seekToEndOfFile()
        handle.write(Data("second\n".utf8))
        try handle.close()
        baseline = fileState(file)
        if let view = webView(of: document) {
            var text = ""
            for _ in 0..<60 where !text.contains("second") {
                try? await Task.sleep(for: .milliseconds(100))
                text = await pageText(view)
            }
            expect(text.contains("second"), "a change on disk is shown")
        }
        try? await Task.sleep(for: .milliseconds(500))
        (same, diff) = unchanged(baseline, fileState(file))
        expect(same, "reloading leaves the file unchanged" + (same ? "" : " (\(diff))"))

        // Save, Duplicate, Rename, Move To, Lock and Unlock are not offered.
        let refused: [Selector] = [#selector(NSDocument.save(_:)), #selector(NSDocument.saveAs(_:)),
                                   #selector(NSDocument.duplicate(_:)), #selector(NSDocument.rename(_:)),
                                   #selector(NSDocument.move(_:)), #selector(NSDocument.lock(_:)),
                                   #selector(NSDocument.unlock(_:)), #selector(NSDocument.revertToSaved(_:))]
        let offered = refused.filter { document.validateUserInterfaceItem(NSMenuItem(title: "", action: $0, keyEquivalent: "")) }
        expect(offered.isEmpty, "no save, rename, move or lock command is offered" + (offered.isEmpty ? "" : " (\(offered))"))

        document.close()
        try? await Task.sleep(for: .milliseconds(800))
        (same, diff) = unchanged(baseline, fileState(file))
        expect(same, "closing leaves the file unchanged" + (same ? "" : " (\(diff))"))
        expect(openFlags(on: file.path).isEmpty, "closing releases the file")

        // A locked (immutable) file stays locked: unlocking would clear the flag.
        let lockedFile = try tempFile("locked.md", "# Locked\n")
        chflags(lockedFile.path, UInt32(UF_IMMUTABLE))
        defer { chflags(lockedFile.path, 0) }
        let lockedDoc = try ViewerDocument(contentsOf: lockedFile, ofType: "net.daringfireball.markdown")
        var unlockedBool: Bool?
        var unlockError: (any Error)?
        lockedDoc.unlock { (ok: Bool) in unlockedBool = ok }
        lockedDoc.unlock { (error: (any Error)?) in unlockError = error }
        var info = stat()
        lstat(lockedFile.path, &info)
        expect(unlockedBool == false && unlockError != nil && info.st_flags & UInt32(UF_IMMUTABLE) != 0,
               "unlocking a locked file is refused and the file stays locked")
        lockedDoc.close()
    }

    // MARK: D7 with restored documents

    /// D7: what must keep the app running even with no document window.
    func quitBlockerChecks() async throws {
        print("M2: the app stays running while an Open panel, an open or Make Default is under way (D7)")
        await closeAll()
        let controller = NSDocumentController.shared
        var quit = false
        ViewerDocumentController.terminate = { quit = true }
        defer { ViewerDocumentController.terminate = {} }
        func blocker() -> String { ViewerDocumentController.idleBlocker() ?? "nothing" }

        // File > Open with a panel the caller made.
        let panel = NSOpenPanel()
        var response: Int?
        controller.beginOpenPanel(panel, forTypes: nil) { response = $0 }
        try? await Task.sleep(for: .milliseconds(300))
        expect(blocker() == "Open panel", "an Open panel keeps the app running (blocked by \(blocker()))")
        ViewerDocumentController.terminateWhenIdle()
        try? await Task.sleep(for: .milliseconds(800))
        expect(!quit, "the app does not quit while the Open panel is up")
        panel.cancel(nil)
        let answered = await wait(until: { response != nil }, timeout: 3)
        var quitInTime = await wait(until: { quit }, timeout: 3)
        expect(answered && quitInTime, "cancelling the Open panel with no document quits the app"
               + (quitInTime ? "" : " (blocked by \(blocker()))"))

        // File > Open and the launch panel: AppKit makes the panel.
        quit = false
        var urls: [URL]??
        controller.beginOpenPanel { urls = .some($0) }
        let shown = await wait(until: { NSApp.windows.contains { $0 is NSOpenPanel && $0.isVisible } }, timeout: 3)
        expect(shown && blocker() == "Open panel", "AppKit's Open panel keeps the app running (blocked by \(blocker()))")
        for window in NSApp.windows { (window as? NSOpenPanel)?.cancel(nil) }
        quitInTime = await wait(until: { quit }, timeout: 3)
        expect(urls != nil && quitInTime, "cancelling AppKit's Open panel quits the app"
               + (quitInTime ? "" : " (blocked by \(blocker()))"))

        // An open that has started but not finished.
        quit = false
        let file = try tempFile("pending.md", "# Pending\n")
        var finished = false
        controller.openDocument(withContentsOf: file, display: true) { _, _, _ in finished = true }
        if finished {
            print("  skip pending open: AppKit finished the open before returning")
        } else {
            expect(ViewerDocumentController.idleBlocker() != nil, "an open in progress keeps the app running")
        }
        _ = await wait(until: { finished })
        await closeAll()

        // Make Default waits on macOS's prompt in another process; see DefaultAppHandler.
        quit = false
        ViewerDocumentController.beginActivity("setting the default app")
        ViewerDocumentController.terminateWhenIdle()
        try? await Task.sleep(for: .milliseconds(800))
        expect(!quit && blocker() == "setting the default app", "Make Default keeps the app running (blocked by \(blocker()))")
        ViewerDocumentController.endActivity("setting the default app")
        quitInTime = await wait(until: { quit }, timeout: 3)
        expect(quitInTime, "the app quits once Make Default ends" + (quitInTime ? "" : " (blocked by \(blocker()))"))
    }

    func reopenFailureCheck() async {
        print("M2: a restored document that fails to open does not leave a windowless app (D7)")
        var quit = false
        ViewerDocumentController.terminate = { quit = true }
        let missing = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("pp-check-gone-\(UUID().uuidString).md")
        var failed = false
        NSDocumentController.shared.reopenDocument(for: missing, withContentsOf: missing, display: true) { _, _, error in
            failed = error != nil
        }
        let quitInTime = await wait(until: { quit }, timeout: 3)
        expect(failed && quitInTime, "the app quits after the failed reopen"
               + (quitInTime ? "" : " (blocked by \(ViewerDocumentController.idleBlocker() ?? "nothing"))"))
        ViewerDocumentController.terminate = {}
    }
}
