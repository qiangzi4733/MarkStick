import AppKit

@MainActor
protocol NoteWindowControllerDelegate: AnyObject {
    func noteWindowControllerDidClose(_ controller: NoteWindowController)
    func noteWindowControllerDidDelete(_ controller: NoteWindowController)
}

/// Owns one note's window: editing, color, collapse, float, translucency, and saving.
final class NoteWindowController: NSWindowController, NSWindowDelegate, NSTextViewDelegate {
    let note: Note
    private let store: NoteStore
    weak var delegate: NoteWindowControllerDelegate?

    private let titleBar = TitleBarView()
    private let scrollView: NSScrollView
    private let textView: NoteTextView
    private let background = NSBox()

    init(note: Note, store: NoteStore) {
        self.note = note
        self.store = store
        (scrollView, textView) = NoteTextView.makeScrollable()
        let window = NoteWindow(frame: note.state.frame)
        super.init(window: window)
        window.delegate = self
        buildContent(in: window)
        textView.delegate = self
        textView.string = note.text
        restyle()
        applyState()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func buildContent(in window: NSWindow) {
        background.boxType = .custom
        background.borderWidth = 0
        background.cornerRadius = 0
        background.contentViewMargins = .zero
        window.contentView = background

        titleBar.delegate = self
        for view in [titleBar, scrollView] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            background.addSubview(view)
        }
        NSLayoutConstraint.activate([
            titleBar.topAnchor.constraint(equalTo: background.topAnchor),
            titleBar.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            titleBar.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            titleBar.heightAnchor.constraint(equalToConstant: TitleBarView.height),
            scrollView.topAnchor.constraint(equalTo: titleBar.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: background.bottomAnchor),
        ])
    }

    // MARK: State

    private func applyState() {
        guard let window else { return }
        background.fillColor = note.state.color.background
        titleBar.fillColor = note.state.color.titleBar
        window.level = note.state.isFloating ? .floating : .normal
        window.alphaValue = note.state.isTranslucent ? 0.78 : 1
        applyCollapsedLayout()
        updateTitle()
    }

    private func applyCollapsedLayout() {
        guard let window else { return }
        let collapsed = note.state.isCollapsed
        scrollView.isHidden = collapsed
        titleBar.isCollapsed = collapsed
        if collapsed {
            window.minSize = NSSize(width: NoteWindow.minimumSize.width, height: TitleBarView.height)
            window.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: TitleBarView.height)
        } else {
            window.minSize = NoteWindow.minimumSize
            window.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        }
    }

    private func updateTitle() {
        let title = note.title
        titleBar.title = title
        guard let window else { return }
        window.title = title
        if window.isVisible {
            NSApp.changeWindowsItem(window, title: title, filename: false)
        }
    }

    private func stateChanged() {
        store.stateDidChange()
    }

    private func restyle() {
        guard let storage = textView.textStorage else { return }
        MarkdownHighlighter.highlight(storage)
        textView.typingAttributes = MarkdownHighlighter.baseAttributes
    }

    // MARK: Showing and closing

    func show(makeKey: Bool) {
        guard let window else { return }
        if makeKey {
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(textView)
        } else {
            window.orderFront(nil)
        }
        NSApp.addWindowsItem(window, title: note.title, filename: false)
    }

    /// Hides the note but keeps its file. An empty note is simply discarded.
    @objc func closeNote(_ sender: Any?) {
        if note.isEmpty {
            window?.orderOut(nil)
            delegate?.noteWindowControllerDidDelete(self)
            return
        }
        note.state.isOpen = false
        stateChanged()
        window?.orderOut(nil)
        delegate?.noteWindowControllerDidClose(self)
    }

    @objc func deleteNote(_ sender: Any?) {
        if !note.isEmpty {
            let alert = NSAlert()
            alert.messageText = "Delete “\(note.title)”?"
            alert.informativeText = "The note will be moved to the Trash."
            alert.addButton(withTitle: "Move to Trash")
            alert.addButton(withTitle: "Cancel")
            alert.buttons[0].hasDestructiveAction = true
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        window?.orderOut(nil)
        delegate?.noteWindowControllerDidDelete(self)
    }

    // MARK: Menu actions

    @objc func setNoteColor(_ sender: NSMenuItem) {
        guard NoteColor.allCases.indices.contains(sender.tag) else { return }
        note.state.color = NoteColor.allCases[sender.tag]
        applyState()
        stateChanged()
    }

    @objc func toggleCollapsed(_ sender: Any?) {
        guard let window else { return }
        var frame = window.frame
        if note.state.isCollapsed {
            let height = max(note.state.expandedHeight, NoteWindow.minimumSize.height)
            frame.origin.y = frame.maxY - height
            frame.size.height = height
            note.state.isCollapsed = false
        } else {
            note.state.expandedHeight = frame.height
            frame.origin.y = frame.maxY - TitleBarView.height
            frame.size.height = TitleBarView.height
            note.state.isCollapsed = true
        }
        // Loosen size limits first so the frame change isn't clamped.
        window.minSize = NSSize(width: NoteWindow.minimumSize.width, height: TitleBarView.height)
        window.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        window.setFrame(frame, display: true, animate: true)
        applyCollapsedLayout()
        if !note.state.isCollapsed { window.makeFirstResponder(textView) }
        note.state.frame = window.frame
        stateChanged()
    }

    @objc func toggleFloating(_ sender: Any?) {
        note.state.isFloating.toggle()
        applyState()
        stateChanged()
    }

    @objc func toggleTranslucent(_ sender: Any?) {
        note.state.isTranslucent.toggle()
        applyState()
        stateChanged()
    }

    // MARK: NSWindowDelegate

    func windowDidMove(_ notification: Notification) {
        guard let window else { return }
        note.state.frame = window.frame
        stateChanged()
    }

    func windowDidResize(_ notification: Notification) {
        guard let window else { return }
        note.state.frame = window.frame
        if !note.state.isCollapsed { note.state.expandedHeight = window.frame.height }
        stateChanged()
    }

    // MARK: NSTextViewDelegate

    func textDidChange(_ notification: Notification) {
        note.text = textView.string
        restyle()
        updateTitle()
        store.textDidChange(note)
    }
}

extension NoteWindowController: TitleBarViewDelegate {
    func titleBarDidRequestClose() { closeNote(nil) }
    func titleBarDidRequestToggleCollapse() { toggleCollapsed(nil) }
}

extension NoteWindowController: NSMenuItemValidation {
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(setNoteColor(_:)):
            item.state = NoteColor.allCases.firstIndex(of: note.state.color) == item.tag ? .on : .off
        case #selector(toggleCollapsed(_:)):
            item.title = note.state.isCollapsed ? "Expand" : "Collapse"
        case #selector(toggleFloating(_:)):
            item.state = note.state.isFloating ? .on : .off
        case #selector(toggleTranslucent(_:)):
            item.state = note.state.isTranslucent ? .on : .off
        default:
            break
        }
        return true
    }
}
