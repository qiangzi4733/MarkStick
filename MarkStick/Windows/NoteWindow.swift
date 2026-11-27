import AppKit

/// A borderless, resizable note window. The title strip is `NoteHeaderView`.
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
        // Notes are paper-colored in both light and dark mode, so their text stays dark (like Stickies).
        appearance = NSAppearance(named: .aqua)
    }

    // Borderless windows can't take keyboard focus by default.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// A visible resize handle in the note's bottom-right corner. The window's rounded corner is
/// transparent, so the system resize area there doesn't catch the mouse; this grip does.
final class ResizeGripView: NSView {
    static let size: CGFloat = 16

    /// Shown more strongly while the mouse is over the note.
    var isEmphasized = false { didSet { needsDisplay = true } }
    private var isHovering = false { didSet { needsDisplay = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        toolTip = String(localized: "Drag to Resize")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func draw(_ dirtyRect: NSRect) {
        let alpha: CGFloat = isHovering ? 0.55 : (isEmphasized ? 0.35 : 0.18)
        NSColor.labelColor.withAlphaComponent(alpha).setStroke()
        // Three short diagonal lines toward the corner.
        let path = NSBezierPath()
        path.lineWidth = 1.2
        path.lineCapStyle = .round
        for length in [4.0, 8.0, 12.0] as [CGFloat] {
            path.move(to: NSPoint(x: bounds.maxX - 3, y: bounds.minY + 3 + length))
            path.line(to: NSPoint(x: bounds.maxX - 3 - length, y: bounds.minY + 3))
        }
        path.stroke()
    }

    override func resetCursorRects() {
        if #available(macOS 15.0, *) {
            addCursorRect(bounds, cursor: .frameResize(position: .bottomRight, directions: .all))
        } else {
            addCursorRect(bounds, cursor: .crosshair)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) { isHovering = true }
    override func mouseExited(with event: NSEvent) { isHovering = false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Resizes from the bottom-right corner, keeping the top-left corner in place.
    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let start = NSEvent.mouseLocation
        let startFrame = window.frame
        while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]), next.type == .leftMouseDragged {
            let location = NSEvent.mouseLocation
            let width = min(max(startFrame.width + location.x - start.x, window.minSize.width), window.maxSize.width)
            let height = min(max(startFrame.height - (location.y - start.y), window.minSize.height), window.maxSize.height)
            window.setFrame(NSRect(x: startFrame.minX, y: startFrame.maxY - height, width: width, height: height),
                            display: true)
        }
    }
}
