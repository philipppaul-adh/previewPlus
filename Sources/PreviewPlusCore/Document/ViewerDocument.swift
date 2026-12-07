import AppKit

/// A read-only document (R4). It never reads the file into memory itself (the renderer does) and
/// refuses every save path, so the opened file is never written, renamed, or locked.
@objc(PPViewerDocument)
public final class ViewerDocument: NSDocument {
    public override class var autosavesInPlace: Bool { false }
    public override class func canConcurrentlyReadDocuments(ofType typeName: String) -> Bool { false }
    public override class var usesUbiquitousStorage: Bool { false }

    public override func read(from url: URL, ofType typeName: String) throws {
        guard RendererRegistry.rendererType(forTypeName: typeName) != nil
            || RendererRegistry.rendererType(forFile: url) != nil
        else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        // Only regular files: never FIFOs, devices or folders that happen to carry a .md name.
        guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
            throw CocoaError(.fileReadUnknown)
        }
    }

    public override func makeWindowControllers() {
        addWindowController(DocumentWindowController(document: self))
    }

    // MARK: Never write

    public override var isEntireFileLoaded: Bool { true }
    public override func updateChangeCount(_ change: NSDocument.ChangeType) {}
    public override var isDocumentEdited: Bool { false }
    public override var hasUnautosavedChanges: Bool { false }

    public override func data(ofType typeName: String) throws -> Data {
        throw CocoaError(.featureUnsupported)
    }

    public override func write(to url: URL, ofType typeName: String) throws {
        throw CocoaError(.featureUnsupported)
    }

    public override func save(to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType,
                              completionHandler: @escaping (Error?) -> Void) {
        completionHandler(CocoaError(.featureUnsupported))
    }

    public override func autosave(withImplicitCancellability autosavingIsImplicitlyCancellable: Bool,
                                  completionHandler: @escaping (Error?) -> Void) {
        completionHandler(nil)
    }

    public override func move(to url: URL, completionHandler: ((Error?) -> Void)? = nil) {
        completionHandler?(CocoaError(.featureUnsupported))
    }

    public override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(save(_:)), #selector(saveAs(_:)), #selector(saveTo(_:)), #selector(revertToSaved(_:)),
             #selector(duplicate(_:)), #selector(rename(_:)), #selector(move(_:)),
             #selector(lock(_:)), #selector(unlock(_:)), #selector(browseVersions(_:)):
            return false
        default:
            return super.validateUserInterfaceItem(item)
        }
    }

    public override func lock(completionHandler: ((Error?) -> Void)? = nil) {
        completionHandler?(CocoaError(.featureUnsupported))
    }
}
