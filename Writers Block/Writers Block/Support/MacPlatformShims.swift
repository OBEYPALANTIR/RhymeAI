#if os(macOS)
import SwiftUI

// Stand-ins that let the screens shared with iOS keep their iOS-only
// navigation-bar and keyboard modifiers without an `#if` at every call site.
// On macOS each one is a no-op or the matching window-toolbar placement.

enum NavigationBarTitleDisplayModeShim {
    case automatic, inline, large
}

enum TextInputAutocapitalizationShim {
    case never, words, sentences, characters
}

extension View {
    /// A Mac window's toolbar has no large-title mode.
    func navigationBarTitleDisplayMode(_ mode: NavigationBarTitleDisplayModeShim) -> some View { self }

    /// A Mac window has no navigation bar to hide.
    func navigationBarHidden(_ hidden: Bool) -> some View { self }

    /// A Mac keyboard has no automatic capitalization to configure.
    func textInputAutocapitalization(_ autocapitalization: TextInputAutocapitalizationShim?) -> some View { self }
}

extension ToolbarItemPlacement {
    static var topBarLeading: ToolbarItemPlacement { .navigation }
    static var topBarTrailing: ToolbarItemPlacement { .primaryAction }
}

extension ToolbarPlacement {
    static var navigationBar: ToolbarPlacement { .windowToolbar }
}

@MainActor
enum MacEditorFontScale {
    static let storageKey = "macEditorFontSize"
    static let defaultSize: CGFloat = 16
    static let minSize: CGFloat = 12
    static let maxSize: CGFloat = 32
    static let step: CGFloat = 2
    static let didChange = Notification.Name("macEditorFontSizeDidChange")

    static func clamped(_ size: CGFloat) -> CGFloat {
        size.isNaN ? defaultSize : min(max(size, minSize), maxSize)
    }

    static var currentSize: CGFloat {
        get {
            guard let size = UserDefaults.standard.object(forKey: storageKey) as? NSNumber else { return defaultSize }
            return clamped(CGFloat(size.doubleValue))
        }
        set {
            let size = clamped(newValue)
            let changed = size != currentSize
            UserDefaults.standard.set(Double(size), forKey: storageKey)
            if changed { NotificationCenter.default.post(name: didChange, object: nil) }
        }
    }

    static var canZoomIn: Bool { currentSize < maxSize }
    static var canZoomOut: Bool { currentSize > minSize }
    static var isDefault: Bool { currentSize == defaultSize }

    static func zoomIn() { currentSize += step }
    static func zoomOut() { currentSize -= step }
    static func reset() { currentSize = defaultSize }
}
#endif
