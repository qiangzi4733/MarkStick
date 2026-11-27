import AppKit

@MainActor
protocol TitleBarViewDelegate: AnyObject {
    func titleBarDidRequestClose()
    func titleBarDidRequestToggleCollapse()
}

/// The thin strip at the top of a note: drag to move, double-click to collapse,
/// close and collapse buttons appear on hover. When collapsed it shows the note's title.
final class TitleBarView: NSView {
    static let height: CGFloat = 18

    weak var delegate: TitleBarViewDelegate?

    var fillColor: NSColor = .clear { didSet { needsDisplay = true } }
    var title = "" { didSet { titleLabel.stringValue = title } }
    var isCollapsed = false { didSet { updateVisibility() } }

    private let titleLabel = NSTextField(labelWithString: "")
    private lazy var closeButton = makeButton(symbol: "xmark", label: "Close Note", action: #selector(closeClicked))
    private lazy var collapseButton = makeButton(symbol: "rectangle.compress.vertical", label: "Collapse Note",
                                                 action: #selector(collapseClicked))
    private var isHovering = false { didSet { updateVisibility() } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        titleLabel.font = .systemFont(ofSize: 11, weight: .medium)
        titleLabel.textColor = .secondaryLabelColor
        titleLabel.lineBreakMode = .byTruncatingTail

        for view in [closeButton, collapseButton, titleLabel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            closeButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            closeButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            collapseButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            collapseButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: closeButton.trailingAnchor, constant: 4),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: collapseButton.leadingAnchor, constant: -4),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        updateVisibility()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func makeButton(symbol: String, label: String, action: Selector) -> NSButton {
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: 9, weight: .semibold))
        let button = NSButton(image: image ?? NSImage(), target: self, action: action)
        button.isBordered = false
        button.contentTintColor = .secondaryLabelColor
        button.toolTip = label
        return button
    }

    private func updateVisibility() {
        closeButton.isHidden = !isHovering && !isCollapsed
        collapseButton.isHidden = !isHovering
        titleLabel.isHidden = !isCollapsed
    }

    override func draw(_ dirtyRect: NSRect) {
        fillColor.setFill()
        bounds.fill()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) { isHovering = true }
    override func mouseExited(with event: NSEvent) { isHovering = false }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            delegate?.titleBarDidRequestToggleCollapse()
        } else {
            window?.performDrag(with: event)
        }
    }

    // Let the first click on an inactive note start a drag.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    @objc private func closeClicked() { delegate?.titleBarDidRequestClose() }
    @objc private func collapseClicked() { delegate?.titleBarDidRequestToggleCollapse() }
}
