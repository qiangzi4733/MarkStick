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

    private let surface = NoteSurfaceView()
    private let header = NoteHeaderView()
    private let scrollView: NSScrollView
    private let textView: NoteTextView
    private let resizeGrip = ResizeGripView()
    /// Pins the editor above the bottom margin. Released while collapsed, or it would hold the
    /// window taller than the header and push the title off-center.
    private var scrollViewBottom: NSLayoutConstraint!
    /// Where Markdown markers are currently shown (the lines being edited).
    private var revealedRange: NSRange?
    private var isPrinting = false

    init(note: Note, store: NoteStore) {
        self.note = note
        self.store = store
        (scrollView, textView) = NoteTextView.makeScrollable()
        let window = NoteWindow(frame: note.state.frame)
        super.init(window: window)
        window.delegate = self
        buildContent(in: window)
        textView.delegate = self
        textView.noteMenuItems = { [weak self] in self?.noteMenuItems() ?? [] }
        textView.onMouseUp = { [weak self] in self?.revealSelectedLines() }
        textView.string = note.text
        restyle()
        applyState()
        NotificationCenter.default.addObserver(self, selector: #selector(preferencesDidChange(_:)),
                                               name: Preferences.didChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func buildContent(in window: NSWindow) {
        window.contentView = surface
        let content = surface.contentView
        header.delegate = self
        for view in [header, scrollView, resizeGrip] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        scrollViewBottom = scrollView.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -8)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: content.topAnchor),
            header.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: NoteHeaderView.height),
            scrollView.topAnchor.constraint(equalTo: header.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scrollViewBottom,
            resizeGrip.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -3),
            resizeGrip.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -3),
            resizeGrip.widthAnchor.constraint(equalToConstant: ResizeGripView.size),
            resizeGrip.heightAnchor.constraint(equalToConstant: ResizeGripView.size),
        ])
    }

    // MARK: State

    private func applyState() {
        guard let window else { return }
        surface.apply(color: note.state.color, translucent: note.state.isTranslucent)
        header.color = note.state.color
        header.isFloating = note.state.isFloating
        window.level = note.state.isFloating ? .floating : .normal
        applyCollapsedLayout()
        updateTitle()
        window.invalidateShadow()
    }

    private func applyCollapsedLayout() {
        guard let window else { return }
        let collapsed = note.state.isCollapsed
        scrollView.isHidden = collapsed
        scrollViewBottom.isActive = !collapsed
        resizeGrip.isHidden = collapsed
        header.isCollapsed = collapsed
        if collapsed {
            window.minSize = NSSize(width: NoteWindow.minimumSize.width, height: NoteHeaderView.height)
            window.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: NoteHeaderView.height)
            // Older versions saved collapsed notes a little taller than the header.
            var frame = window.frame
            if frame.height != NoteHeaderView.height {
                frame.origin.y = frame.maxY - NoteHeaderView.height
                frame.size.height = NoteHeaderView.height
                window.setFrame(frame, display: true)
            }
        } else {
            window.minSize = NoteWindow.minimumSize
            window.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        }
    }

    private func updateTitle() {
        let title = note.title
        header.title = title
        guard let window else { return }
        window.title = title
        if window.isVisible {
            NSApp.changeWindowsItem(window, title: title, filename: false)
        }
    }

    private func stateChanged() {
        store.stateDidChange()
    }

    /// Markers show on the lines with the selection while the note is being edited,
    /// and everywhere if live preview is off.
    private func currentRevealRange() -> NSRange? {
        let text = textView.string as NSString
        if !Preferences.shared.hidesMarkup { return NSRange(location: 0, length: text.length) }
        guard !isPrinting, window?.isKeyWindow == true else { return nil }
        let selection = textView.selectedRange()
        guard NSMaxRange(selection) <= text.length else { return nil }
        return text.paragraphRange(for: selection)
    }

    private func restyle() {
        revealedRange = currentRevealRange()
        textView.restyle(revealing: revealedRange)
    }

    @objc private func preferencesDidChange(_ notification: Notification) {
        textView.font = MarkdownHighlighter.baseFont
        restyle()
    }

    /// Note commands shared by the right-click menu: color, pin, collapse, translucency.
    private func noteMenuItems() -> [NSMenuItem] {
        let colorItem = NSMenuItem(title: String(localized: "Color"), action: nil, keyEquivalent: "")
        let colors = NSMenu()
        for item in MainMenu.colorItems() {
            item.target = self
            colors.addItem(item)
        }
        colorItem.submenu = colors

        let items = [
            colorItem,
            NSMenuItem(title: String(localized: "Float on Top"), action: #selector(toggleFloating(_:)), keyEquivalent: ""),
            NSMenuItem(title: String(localized: "Translucent"), action: #selector(toggleTranslucent(_:)), keyEquivalent: ""),
            NSMenuItem(title: String(localized: "Collapse"), action: #selector(toggleCollapsed(_:)), keyEquivalent: ""),
            NSMenuItem(title: String(localized: "Export…"), action: #selector(exportNote(_:)), keyEquivalent: ""),
        ]
        items.dropFirst().forEach { $0.target = self }
        return items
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

    /// Asks whether to close (keep) or delete the note, like Stickies asks before discarding.
    /// An empty note is simply discarded; with "Ask before closing" off in Settings a note just closes.
    @objc func closeNote(_ sender: Any?) {
        if note.isEmpty {
            window?.orderOut(nil)
            delegate?.noteWindowControllerDidDelete(self)
            return
        }
        guard Preferences.shared.asksBeforeClosing else { return hide() }
        let alert = NSAlert()
        alert.messageText = String(localized: "Close “\(note.title)”?")
        alert.informativeText = String(localized: "Closing keeps the note: reopen it anytime from File ▸ Reopen Closed Note. Deleting moves it to the Trash.")
        alert.addButton(withTitle: String(localized: "Close"))
        let delete = alert.addButton(withTitle: String(localized: "Delete Note"))
        delete.hasDestructiveAction = true
        let cancel = alert.addButton(withTitle: String(localized: "Cancel"))
        cancel.keyEquivalent = "\u{1b}"
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            hide()
        case .alertSecondButtonReturn:
            window?.orderOut(nil)
            delegate?.noteWindowControllerDidDelete(self)
        default:
            break
        }
    }

    /// Hides the note but keeps its file.
    func hide() {
        note.state.isOpen = false
        stateChanged()
        window?.orderOut(nil)
        delegate?.noteWindowControllerDidClose(self)
    }

    @objc func deleteNote(_ sender: Any?) {
        if !note.isEmpty {
            let alert = NSAlert()
            alert.messageText = String(localized: "Delete “\(note.title)”?")
            alert.informativeText = String(localized: "The note will be moved to the Trash.")
            alert.addButton(withTitle: String(localized: "Move to Trash"))
            alert.addButton(withTitle: String(localized: "Cancel"))
            alert.buttons[0].hasDestructiveAction = true
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        window?.orderOut(nil)
        delegate?.noteWindowControllerDidDelete(self)
    }

    // MARK: Note commands

    @objc func exportNote(_ sender: Any?) {
        NoteExporter.export(note, from: window)
    }

    /// Prints the note as it reads: markers hidden, on white paper.
    @objc func printNote(_ sender: Any?) {
        isPrinting = true
        restyle()
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        info.horizontalPagination = .fit
        info.isVerticallyCentered = false
        let operation = NSPrintOperation(view: textView, printInfo: info)
        operation.jobTitle = NoteExporter.fileName(for: note)
        operation.run()
        isPrinting = false
        restyle()
    }

    /// Shows the note: expands it if collapsed and brings it to the front for editing.
    func reveal() {
        if note.state.isCollapsed { toggleCollapsed(nil) }
        show(makeKey: true)
    }

    /// Moves the note without saving each step separately (used by Arrange Notes).
    func move(to frame: CGRect) {
        window?.setFrame(frame, display: true, animate: true)
    }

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
            frame.origin.y = frame.maxY - NoteHeaderView.height
            frame.size.height = NoteHeaderView.height
            note.state.isCollapsed = true
        }
        // Loosen size limits first so the frame change isn't clamped.
        window.minSize = NSSize(width: NoteWindow.minimumSize.width, height: NoteHeaderView.height)
        window.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        if note.state.isCollapsed {
            scrollView.isHidden = true
            scrollViewBottom.isActive = false
        }
        window.setFrame(frame, display: true, animate: true)
        applyCollapsedLayout()
        window.invalidateShadow()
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

    // MARK: Automation

    func append(_ text: String) -> Bool {
        replaceText(in: NSRange(location: (textView.string as NSString).length, length: 0), with: text)
    }

    /// Changes the text as one undoable edit, keeping the user's selection. Returns false,
    /// changing nothing, while an input method is composing (e.g. pinyin).
    func replaceText(in range: NSRange, with text: String) -> Bool {
        guard !textView.hasMarkedText(), let storage = textView.textStorage else { return false }
        let length = (text as NSString).length
        var selection = textView.selectedRange()
        if NSMaxRange(selection) > range.location {
            if selection.location >= NSMaxRange(range) {
                selection.location += length - range.length
            } else {
                // The selected text itself changed: leave the caret there.
                selection = NSRange(location: min(selection.location, range.location + length), length: 0)
            }
        }
        textView.breakUndoCoalescing()
        guard textView.shouldChangeText(in: range, replacementString: text) else { return false }
        storage.replaceCharacters(in: range, with: text)
        textView.setSelectedRange(selection)
        textView.didChangeText()
        textView.breakUndoCoalescing()
        return true
    }

    // MARK: NSWindowDelegate

    func windowDidBecomeKey(_ notification: Notification) {
        // A click into the text shows the markers when the button is released (see `onMouseUp`).
        if NSEvent.pressedMouseButtons & 1 == 0 { restyle() }
        resizeGrip.isEmphasized = true
    }

    func windowDidResignKey(_ notification: Notification) {
        restyle()
        resizeGrip.isEmphasized = false
    }

    func windowDidMove(_ notification: Notification) {
        guard let window else { return }
        note.state.frame = window.frame
        stateChanged()
    }

    func windowDidResize(_ notification: Notification) {
        guard let window else { return }
        note.state.frame = window.frame
        if !note.state.isCollapsed { note.state.expandedHeight = window.frame.height }
        window.invalidateShadow()
        stateChanged()
    }

    // MARK: NSTextViewDelegate

    func textDidChange(_ notification: Notification) {
        // While an input method is composing (e.g. pinyin), leave the text alone:
        // restyling would reset the composing text's look and can disturb the input method.
        // A final change arrives when the text is committed.
        guard !textView.hasMarkedText() else { return }
        note.text = textView.string
        restyle()
        updateTitle()
        store.textDidChange(note)
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        guard !textView.hasMarkedText() else { return }
        guard !textView.isTrackingMouse else { return }
        revealSelectedLines()
    }

    /// Moving to another line hides the markers of the old one and shows the new one's.
    private func revealSelectedLines() {
        if currentRevealRange() != revealedRange {
            restyle()
        } else {
            textView.updateTypingAttributes()
        }
    }
}

extension NoteWindowController: NoteHeaderViewDelegate {
    func headerDidRequestClose() { closeNote(nil) }
    func headerDidRequestToggleCollapse() { toggleCollapsed(nil) }
    func headerDidRequestToggleFloating() { toggleFloating(nil) }

    func headerDidRequestColorMenu(from button: NSView) {
        let menu = NSMenu()
        for item in MainMenu.colorItems(withShortcuts: false) {
            item.target = self
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY - 4), in: button)
    }
}

extension NoteWindowController: NSMenuItemValidation {
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(setNoteColor(_:)):
            item.state = NoteColor.allCases.firstIndex(of: note.state.color) == item.tag ? .on : .off
        case #selector(toggleCollapsed(_:)):
            item.title = note.state.isCollapsed ? String(localized: "Expand") : String(localized: "Collapse")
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
