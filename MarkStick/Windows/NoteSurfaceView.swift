import AppKit

/// The note's background: Liquid Glass on macOS 26 (a vibrancy blur on earlier systems),
/// with the note's paper color laid over it. The color is drawn here rather than through the
/// glass tint, because the system drops glass tint on inactive windows and notes must keep
/// their color. Put the note's views in `contentView`.
final class NoteSurfaceView: NSView {
    static let cornerRadius: CGFloat = 16

    let contentView = NSView()
    private var material: NSView!
    private let paper = PaperView()

    override init(frame: NSRect) {
        super.init(frame: frame)
        let container = NSView()
        for view in [paper, contentView] {
            view.frame = container.bounds
            view.autoresizingMask = [.width, .height]
            container.addSubview(view)
        }

        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = Self.cornerRadius
            glass.contentView = container
            material = glass
        } else {
            let blur = NSVisualEffectView()
            blur.material = .popover
            blur.blendingMode = .behindWindow
            blur.state = .active
            blur.maskImage = Self.roundedMask(radius: Self.cornerRadius)
            container.frame = blur.bounds
            container.autoresizingMask = [.width, .height]
            blur.addSubview(container)
            material = blur
        }
        material.frame = bounds
        material.autoresizingMask = [.width, .height]
        addSubview(material)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func apply(color: NoteColor, translucent: Bool) {
        // Translucent notes let more of the glass (and the desktop behind it) show through.
        paper.color = color.paper.withAlphaComponent(translucent ? 0.5 : 0.86)
        if #available(macOS 26.0, *), let glass = material as? NSGlassEffectView {
            glass.style = translucent ? .clear : .regular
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

/// Fills itself with the note's paper color, clipped to the note's rounded corners.
private final class PaperView: NSView {
    var color: NSColor = .clear { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        let radius = NoteSurfaceView.cornerRadius
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
    }
}
