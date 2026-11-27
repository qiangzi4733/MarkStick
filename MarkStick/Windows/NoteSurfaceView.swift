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

        // The glass (or blur) is only the backdrop. Paper and content sit on top of it as
        // siblings, not inside the glass's content view: the glass adapts the colors of
        // content placed in it to what's behind the window, which turned note text white
        // over dark desktops after collapsing and expanding.
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = Self.cornerRadius
            material = glass
        } else {
            let blur = NSVisualEffectView()
            blur.material = .popover
            blur.blendingMode = .behindWindow
            blur.state = .active
            blur.maskImage = Self.roundedMask(radius: Self.cornerRadius)
            material = blur
        }
        for view in [material!, container] {
            view.frame = bounds
            view.autoresizingMask = [.width, .height]
            addSubview(view)
        }

        // Clip everything — glass, paper and content — to one continuous rounded shape,
        // so no square corner of the glass backdrop shows and the window shadow follows the curve.
        wantsLayer = true
        layer?.cornerRadius = Self.cornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func apply(color: NoteColor, translucent: Bool) {
        // Translucent notes let more of the desktop show through, but keep the frosted blur,
        // so text in windows behind (other notes, say) stays blurred and doesn't compete.
        paper.color = color.paper.withAlphaComponent(translucent ? 0.6 : 0.86)
        if #available(macOS 26.0, *), let glass = material as? NSGlassEffectView {
            glass.style = .regular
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

/// Fills itself with the note's paper color (the surface clips it to the rounded shape).
private final class PaperView: NSView {
    var color: NSColor = .clear { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        bounds.fill()
    }
}
