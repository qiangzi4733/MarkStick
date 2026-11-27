import AppKit

@MainActor
protocol NoteHeaderViewDelegate: AnyObject {
    func headerDidRequestClose()
    func headerDidRequestToggleCollapse()
    func headerDidRequestToggleFloating()
    func headerDidRequestColorMenu(from button: NSView)
}

/// The top strip of a note. Drag to move, double-click to collapse.
/// Controls fade in on hover; the pin stays visible while the note floats on top.
final class NoteHeaderView: NSView {
    static let height: CGFloat = 32

    weak var delegate: NoteHeaderViewDelegate?

    var title = "" { didSet { update() } }
    var isCollapsed = false { didSet { update() } }
    var isFloating = false { didSet { update() } }
    var color: NoteColor = .yellow { didSet { update() } }

    private let titleLabel = NSTextField(labelWithString: "")
    private let closeButton = HeaderButton(symbol: "xmark")
    private let colorButton = HeaderButton(symbol: "circle.fill")
    private let pinButton = HeaderButton(symbol: "pin.fill")
    private let collapseButton = HeaderButton(symbol: "chevron.up")
    private var isHovering = false { didSet { update() } }
    /// Name of the button under the mouse, shown in place of the title so controls are discoverable.
    private var hint: String? { didSet { update() } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        titleLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        closeButton.toolTip = String(localized: "Close Note")
        colorButton.toolTip = String(localized: "Note Color")
        pinButton.toolTip = String(localized: "Float on Top")
        closeButton.onClick = { [weak self] in self?.delegate?.headerDidRequestClose() }
        colorButton.onClick = { [weak self] in
            guard let self else { return }
            delegate?.headerDidRequestColorMenu(from: colorButton)
        }
        pinButton.onClick = { [weak self] in self?.delegate?.headerDidRequestToggleFloating() }
        collapseButton.onClick = { [weak self] in self?.delegate?.headerDidRequestToggleCollapse() }
        for button in [closeButton, colorButton, pinButton, collapseButton] {
            button.onHover = { [weak self, weak button] hovering in
                self?.hint = hovering ? button?.toolTip : nil
            }
        }

        let trailing = NSStackView(views: [colorButton, pinButton, collapseButton])
        trailing.spacing = 4
        for view in [closeButton, titleLabel, trailing] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            closeButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            closeButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: closeButton.trailingAnchor, constant: 4),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailing.leadingAnchor, constant: -6),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            trailing.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            trailing.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        update()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func update() {
        let showControls = isHovering
        closeButton.isHidden = !showControls && !isCollapsed
        colorButton.isHidden = !showControls
        collapseButton.isHidden = !showControls && !isCollapsed
        pinButton.isHidden = !showControls && !isFloating
        if let hint, showControls {
            titleLabel.stringValue = hint
            titleLabel.textColor = .secondaryLabelColor
            titleLabel.font = .systemFont(ofSize: 11, weight: .medium)
            titleLabel.isHidden = false
        } else {
            titleLabel.stringValue = title
            titleLabel.textColor = .labelColor
            titleLabel.font = .systemFont(ofSize: 12, weight: .semibold)
            titleLabel.isHidden = !isCollapsed
        }

        colorButton.symbolTint = color.ink
        pinButton.symbolTint = isFloating ? .controlAccentColor : nil
        pinButton.toolTip = isFloating ? String(localized: "Stop Floating on Top") : String(localized: "Float on Top")
        collapseButton.symbol = isCollapsed ? "chevron.down" : "chevron.up"
        collapseButton.toolTip = isCollapsed ? String(localized: "Expand Note") : String(localized: "Collapse Note")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) { isHovering = true }
    override func mouseExited(with event: NSEvent) { isHovering = false; hint = nil }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            delegate?.headerDidRequestToggleCollapse()
        } else {
            window?.performDrag(with: event)
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// A round icon button with a soft hover highlight and a roomy click target.
final class HeaderButton: NSView {
    static let size: CGFloat = 24
    var onClick: (() -> Void)?
    var onHover: ((Bool) -> Void)?
    var symbol: String { didSet { if symbol != oldValue { updateImage() } } }
    var symbolTint: NSColor? { didSet { updateImage() } }
    override var toolTip: String? { didSet { setAccessibilityLabel(toolTip) } }

    private var image: NSImage?
    private var isHovering = false { didSet { needsDisplay = true } }
    private var isPressed = false { didSet { needsDisplay = true } }

    init(symbol: String) {
        self.symbol = symbol
        super.init(frame: NSRect(x: 0, y: 0, width: Self.size, height: Self.size))
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: Self.size),
            heightAnchor.constraint(equalToConstant: Self.size),
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        updateImage()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// All header symbols share one size and weight, colored through a palette so they keep
    /// their proportions (an image view would scale a symbol to fit its frame).
    private func updateImage() {
        let color = symbolTint ?? .secondaryLabelColor
        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: toolTip)?
            .withSymbolConfiguration(config)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        if isHovering {
            NSColor.labelColor.withAlphaComponent(isPressed ? 0.16 : 0.09).setFill()
            NSBezierPath(ovalIn: bounds).fill()
        }
        guard let image else { return }
        // Draw at the symbol's own size, centered and snapped to whole pixels so it stays crisp.
        let size = image.size
        let rect = NSRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                          width: size.width, height: size.height)
        image.draw(in: backingAlignedRect(rect, options: .alignAllEdgesNearest))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) { isHovering = true; onHover?(true) }
    override func mouseExited(with event: NSEvent) { isHovering = false; onHover?(false) }
    override func mouseDown(with event: NSEvent) { isPressed = true }

    override func mouseUp(with event: NSEvent) {
        isPressed = false
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityPerformPress() -> Bool { onClick?(); return true }
}
