import AppKit

/// The six note colors, matching the set (and ⌘1–⌘6 order) of macOS Stickies.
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

    /// The vivid base color; adapts to light and dark appearance.
    var base: NSColor {
        let (light, dark) = rgb
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return Self.color(isDark ? dark : light)
        }
    }

    /// Tint laid over the glass (or blur) behind the note.
    func surfaceTint(translucent: Bool) -> NSColor {
        let (light, dark) = rgb
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let alpha: CGFloat = switch (isDark, translucent) {
            case (false, false): 0.62
            case (false, true): 0.30
            case (true, false): 0.42
            case (true, true): 0.20
            }
            return Self.color(isDark ? dark : light).withAlphaComponent(alpha)
        }
    }

    /// Round swatch for menus and the header color button.
    var swatch: NSImage {
        let fill = Self.color(rgb.light)
        return NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
            let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
            fill.setFill()
            circle.fill()
            NSColor.black.withAlphaComponent(0.18).setStroke()
            circle.lineWidth = 1
            circle.stroke()
            return true
        }
    }

    private typealias RGB = (r: CGFloat, g: CGFloat, b: CGFloat)

    private var rgb: (light: RGB, dark: RGB) {
        switch self {
        case .yellow: ((255, 221, 87), (214, 168, 20))
        case .blue: ((120, 190, 255), (40, 110, 210))
        case .green: ((128, 222, 140), (36, 150, 72))
        case .pink: ((255, 150, 180), (200, 70, 110))
        case .purple: ((186, 160, 255), (120, 80, 210))
        case .gray: ((205, 208, 214), (110, 112, 118))
        }
    }

    private static func color(_ c: RGB) -> NSColor {
        NSColor(srgbRed: c.r / 255, green: c.g / 255, blue: c.b / 255, alpha: 1)
    }
}
