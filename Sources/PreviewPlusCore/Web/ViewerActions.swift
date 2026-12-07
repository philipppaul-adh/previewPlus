import AppKit

/// Menu actions that any renderer view may implement. The menu sends them down the responder
/// chain, so the shell needs no knowledge of which renderer is showing.
@MainActor
@objc public protocol ViewerActions {
    func viewerZoomIn(_ sender: Any?)
    func viewerZoomOut(_ sender: Any?)
    func viewerActualSize(_ sender: Any?)
    func viewerShowFind(_ sender: Any?)
    func viewerFindNext(_ sender: Any?)
    func viewerFindPrevious(_ sender: Any?)
    func viewerToggleFullWidth(_ sender: Any?)
    func viewerToggleTableOfContents(_ sender: Any?)
}
