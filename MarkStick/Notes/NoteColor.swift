import AppKit

/// The six note colors, matching the set (and ⌘1–⌘6 order) of macOS Stickies.
enum NoteColor: String, Codable, CaseIterable, Sendable {
    case yellow, blue, green, pink, purple, gray

    var displayName: String {
        switch self {
        case .yellow: "Yellow"
        case .blue: "Blue"
        case .green: "Green"
        case .pink: "Pink"
        case .purple: "Purple"
        case .gray: "Gray"
        }
    }

    /// Note body background, adapting to light and dark appearance.
    var background: NSColor {
        let (light, dark) = rgb
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return Self.color(isDark ? dark : light)
        }
    }

    /// Title bar strip: the background, slightly deeper.
    var titleBar: NSColor {
        let (light, dark) = rgb
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let base = Self.color(isDark ? dark : light)
            return base.blended(withFraction: isDark ? 0.12 : 0.07, of: isDark ? .white : .black) ?? base
        }
    }

    /// Swatch shown in the Color menu.
    var swatch: NSImage {
        let color = Self.color(rgb.light)
        return NSImage(size: NSSize(width: 16, height: 10), flipped: false) { rect in
            color.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2).fill()
            NSColor.black.withAlphaComponent(0.15).setStroke()
            NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 2, yRadius: 2).stroke()
            return true
        }
    }

    private typealias RGB = (r: CGFloat, g: CGFloat, b: CGFloat)

    private var rgb: (light: RGB, dark: RGB) {
        switch self {
        case .yellow: ((255, 246, 168), (74, 67, 30))
        case .blue: ((173, 236, 255), (30, 60, 74))
        case .green: ((182, 248, 165), (34, 66, 34))
        case .pink: ((255, 196, 200), (76, 40, 46))
        case .purple: ((190, 200, 255), (46, 48, 82))
        case .gray: ((236, 236, 236), (58, 58, 60))
        }
    }

    private static func color(_ c: RGB) -> NSColor {
        NSColor(srgbRed: c.r / 255, green: c.g / 255, blue: c.b / 255, alpha: 1)
    }
}
