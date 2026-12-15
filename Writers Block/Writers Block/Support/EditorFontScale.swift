import Foundation

@MainActor
enum EditorFontScale {
    static let storageKey = "macEditorFontSize"
    static let defaultSize: CGFloat = 16
    static let minSize: CGFloat = 12
    static let maxSize: CGFloat = 32
    static let step: CGFloat = 2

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
            UserDefaults.standard.set(Double(size), forKey: storageKey)
        }
    }

    static var canZoomIn: Bool { currentSize < maxSize }
    static var canZoomOut: Bool { currentSize > minSize }
    static var isDefault: Bool { currentSize == defaultSize }

    static func zoomIn() { currentSize += step }
    static func zoomOut() { currentSize -= step }
    static func reset() { currentSize = defaultSize }
}
