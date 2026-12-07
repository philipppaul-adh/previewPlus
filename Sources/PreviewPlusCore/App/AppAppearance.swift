import AppKit

/// Light or dark, for the whole app. `system` follows macOS (R14); `light` and `dark` override it
/// for every window. Pages follow too: a web view's prefers-color-scheme tracks its appearance.
@MainActor
public enum AppAppearance: String, CaseIterable {
    case system, light, dark

    public static let defaultsKey = "ViewerAppearance"

    public static var current: AppAppearance {
        UserDefaults.standard.string(forKey: defaultsKey).flatMap(AppAppearance.init(rawValue:)) ?? .system
    }

    public var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    public static func set(_ mode: AppAppearance) {
        if mode == .system { UserDefaults.standard.removeObject(forKey: defaultsKey) }
        else { UserDefaults.standard.set(mode.rawValue, forKey: defaultsKey) }
        apply()
    }

    /// Call at launch and after every change.
    public static func apply() {
        NSApp.appearance = switch current {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    /// Switches to the opposite of what the app shows now.
    public static func toggle() {
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        set(isDark ? .light : .dark)
    }
}
