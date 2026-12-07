import Foundation
import UniformTypeIdentifiers

/// Decides which local files the web view may load (R20). Pure logic, unit-tested.
public enum ResourcePolicy {
    /// Resolves a relative path from a `viewer://resource/...` URL against `root`.
    /// Returns nil unless the target, after resolving `..` and symlinks, is a regular file inside
    /// `root` whose type conforms to one of `allowedTypes`.
    public static func resolve(relativePath: String, root: URL, allowedTypes: [UTType]) -> URL? {
        guard !relativePath.isEmpty, !relativePath.hasPrefix("/"), !relativePath.contains("\0") else {
            return nil
        }
        let rootResolved = root.standardizedFileURL.resolvingSymlinksInPath()
        let candidate = rootResolved.appendingPathComponent(relativePath, isDirectory: false)
            .standardizedFileURL
            .resolvingSymlinksInPath()
        guard isInside(candidate, root: rootResolved) else { return nil }

        guard let values = try? candidate.resourceValues(forKeys: [.isRegularFileKey, .contentTypeKey]),
              values.isRegularFile == true
        else { return nil }
        let type = values.contentType ?? UTType(filenameExtension: candidate.pathExtension)
        guard let type, allowedTypes.contains(where: { type.conforms(to: $0) }) else { return nil }
        return candidate
    }

    static func isInside(_ url: URL, root: URL) -> Bool {
        let rootComponents = root.pathComponents
        let components = url.pathComponents
        return components.count > rootComponents.count
            && Array(components.prefix(rootComponents.count)) == rootComponents
    }
}
