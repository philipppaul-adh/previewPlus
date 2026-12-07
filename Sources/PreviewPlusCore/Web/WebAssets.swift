import Foundation

/// Locates the bundled web assets (D6).
public enum WebAssets {
    /// Environment override, used by the snapshot tool and tests when running outside the bundle.
    public static let rootEnvironmentKey = "PREVIEWPLUS_WEB_ROOT"

    nonisolated(unsafe) public static var overrideRoot: URL?

    public static var rootURL: URL? {
        if let overrideRoot { return overrideRoot }
        if let path = ProcessInfo.processInfo.environment[rootEnvironmentKey], !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        if let resources = Bundle.main.resourceURL?.appendingPathComponent("web", isDirectory: true),
           FileManager.default.fileExists(atPath: resources.path) {
            return resources
        }
        return nil
    }
}
