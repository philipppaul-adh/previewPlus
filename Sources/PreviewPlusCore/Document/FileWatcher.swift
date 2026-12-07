import Foundation

/// Watches one file and reports changes (R6). Survives editors that save by writing a new file
/// and renaming it over the old one: on delete or rename it re-opens the path. Opens the file with
/// `O_EVTONLY`, which never blocks other writers or locks the file (R4).
@MainActor
public final class FileWatcher {
    private let currentURL: () -> URL?
    private let onChange: () -> Void
    private var source: DispatchSourceFileSystemObject?
    private var pendingChange: DispatchWorkItem?
    private var reopenAttempts = 0
    private var stopped = false

    /// Delay that merges bursts of events (one save often fires several).
    var debounce: TimeInterval = 0.08

    /// - Parameters:
    ///   - currentURL: returns the file's current location, which may change if the user moves it.
    ///   - onChange: called on the main actor after the file changed.
    public init(currentURL: @escaping () -> URL?, onChange: @escaping () -> Void) {
        self.currentURL = currentURL
        self.onChange = onChange
    }

    public func start() {
        source?.cancel()
        source = nil
        stopped = false
        guard let url = currentURL() else { return }
        let fd = open(url.path, O_EVTONLY | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else {
            scheduleReopen()
            return
        }
        reopenAttempts = 0
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .extend, .attrib, .delete, .rename, .revoke, .link],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let source = self.source else { return }
                self.handle(source.data)
            }
        }
        source.setCancelHandler { close(fd) }
        self.source = source
        source.resume()
    }

    public func stop() {
        stopped = true
        source?.cancel()
        source = nil
        pendingChange?.cancel()
        pendingChange = nil
    }

    private func handle(_ events: DispatchSource.FileSystemEvent) {
        if !events.isDisjoint(with: [.delete, .rename, .revoke]) {
            // The inode we watch is gone or moved; watch whatever now sits at the path. The reopen
            // reports the change once the new file is there, so don't report it twice.
            source?.cancel()
            source = nil
            scheduleReopen()
            return
        }
        scheduleChange()
    }

    /// Polls for the file to come back: every 0.1 s for about 5 s, then every 2 s for as long as
    /// the watcher lives.
    private func scheduleReopen() {
        reopenAttempts += 1
        let delay = reopenAttempts <= 50 ? 0.1 : 2.0
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.source == nil, !self.stopped else { return }
                if let url = self.currentURL(), FileManager.default.fileExists(atPath: url.path) {
                    self.start()
                    self.scheduleChange()
                } else {
                    self.scheduleReopen()
                }
            }
        }
    }

    private func scheduleChange() {
        pendingChange?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.onChange() }
        }
        pendingChange = work
        DispatchQueue.main.asyncAfter(deadline: .now() + debounce, execute: work)
    }

    deinit {
        source?.cancel()
    }
}
