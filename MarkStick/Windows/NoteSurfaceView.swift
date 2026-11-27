import AppKit

/// The note's background: Liquid Glass tinted with the note color on macOS 26,
/// a tinted vibrancy blur on earlier systems. Put the note's views in `contentView`.
final class NoteSurfaceView: NSView {
    static let cornerRadius: CGFloat = 16

    let contentView = NSView()
    private var material: NSView!
    private let fallbackTint = TintView()

    override init(frame: NSRect) {
        super.init(frame: frame)
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = Self.cornerRadius
            glass.contentView = contentView
            material = glass
        } else {
            let blur = NSVisualEffectView()
            blur.material = .popover
            blur.blendingMode = .behindWindow
            blur.state = .active
            blur.maskImage = Self.roundedMask(radius: Self.cornerRadius)
            for view in [fallbackTint, contentView] {
                view.frame = blur.bounds
                view.autoresizingMask = [.width, .height]
                blur.addSubview(view)
            }
            material = blur
        }
        material.frame = bounds
        material.autoresizingMask = [.width, .height]
        addSubview(material)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func apply(color: NoteColor, translucent: Bool) {
        let tint = color.surfaceTint(translucent: translucent)
        if #available(macOS 26.0, *), let glass = material as? NSGlassEffectView {
            glass.style = translucent ? .clear : .regular
            glass.tintColor = tint
        } else {
            fallbackTint.color = tint
        }
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

/// Fills itself with a (dynamic) color, resolved for the current appearance on every draw.
private final class TintView: NSView {
    var color: NSColor = .clear { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        bounds.fill()
    }
}
