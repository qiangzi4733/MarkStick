import AppKit

/// A borderless, resizable note window. The thin title strip is drawn by `TitleBarView`.
final class NoteWindow: NSWindow {
    static let minimumSize = NSSize(width: 180, height: 96)

    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .resizable], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        hasShadow = true
        isOpaque = false
        backgroundColor = .clear
        minSize = Self.minimumSize
        collectionBehavior = [.managed, .fullScreenAuxiliary]
        // Borderless windows are left out of the Window menu unless asked.
        isExcludedFromWindowsMenu = false
    }

    // Borderless windows can't take keyboard focus by default.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
