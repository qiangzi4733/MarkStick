import AppKit

/// The six note colors, matching the set (and ⌘1–⌘6 order) of macOS Stickies.
/// Like Stickies, notes stay paper-colored with dark text in both light and dark mode.
enum NoteColor: String, Codable, CaseIterable, Sendable {
    case yellow, blue, green, pink, purple, gray

    var displayName: String {
        switch self {
        case .yellow: String(localized: "Yellow")
        case .blue: String(localized: "Blue")
        case .green: String(localized: "Green")
        case .pink: String(localized: "Pink")
        case .purple: String(localized: "Purple")
        case .gray: String(localized: "Gray")
        }
    }

    /// The note's paper color, laid over the glass.
    var paper: NSColor { Self.color(rgb.paper) }

    /// A deeper shade of the color, for swatches and the header color button.
    var ink: NSColor { Self.color(rgb.ink) }

    /// Round swatch for menus.
    var swatch: NSImage {
        let fill = ink
        return NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
            let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
            fill.setFill()
            circle.fill()
            NSColor.black.withAlphaComponent(0.15).setStroke()
            circle.lineWidth = 1
            circle.stroke()
            return true
        }
    }

    private typealias RGB = (r: CGFloat, g: CGFloat, b: CGFloat)

    private var rgb: (paper: RGB, ink: RGB) {
        switch self {
        case .yellow: ((255, 240, 150), (245, 196, 30))
        case .blue: ((190, 226, 255), (64, 156, 245))
        case .green: ((200, 240, 182), (76, 190, 90))
        case .pink: ((255, 208, 218), (240, 110, 150))
        case .purple: ((218, 208, 255), (150, 115, 235))
        case .gray: ((232, 232, 235), (150, 152, 160))
        }
    }

    private static func color(_ c: RGB) -> NSColor {
        NSColor(srgbRed: c.r / 255, green: c.g / 255, blue: c.b / 255, alpha: 1)
    }
}
