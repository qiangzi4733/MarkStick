import AppKit

/// The note editor: plain Markdown text, styled live, with clickable task boxes and ⌘-click links.
final class NoteTextView: NSTextView {
    /// Note commands (color, pin, collapse…) placed at the top of the right-click menu.
    var noteMenuItems: (() -> [NSMenuItem])?

    /// New text (including input-method text still being composed, e.g. pinyin) takes the
    /// font of the text right before the caret, so typing in a heading stays heading-sized.
    func updateTypingAttributes() {
        guard let storage = textStorage else { return }
        var attributes = MarkdownHighlighter.baseAttributes
        let location = selectedRange().location
        let text = storage.string as NSString
        var source: Int?
        if location > 0, location - 1 < storage.length,
           !CharacterSet.newlines.contains(UnicodeScalar(text.character(at: location - 1)) ?? " ") {
            source = location - 1
        } else if location < storage.length,
                  !CharacterSet.newlines.contains(UnicodeScalar(text.character(at: location)) ?? " ") {
            source = location
        }
        if let source, let font = storage.attribute(.font, at: source, effectiveRange: nil) as? NSFont {
            attributes[.font] = font
        }
        typingAttributes = attributes
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        guard let items = noteMenuItems?(), !items.isEmpty else { return menu }
        menu.insertItem(.separator(), at: 0)
        for item in items.reversed() {
            menu.insertItem(item, at: 0)
        }
        return menu
    }

    /// Configures a text view for Markdown editing inside a transparent scroll view.
    static func makeScrollable() -> (NSScrollView, NoteTextView) {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        let textView = NoteTextView(frame: .zero)
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainerInset = NSSize(width: 10, height: 2)

        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.font = MarkdownHighlighter.baseFont
        textView.typingAttributes = MarkdownHighlighter.baseAttributes

        // Smart substitutions break Markdown syntax (e.g. quotes in code, "--" in rules).
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isAutomaticTextCompletionEnabled = false
        textView.smartInsertDeleteEnabled = false

        scrollView.documentView = textView
        return (scrollView, textView)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let index = characterIndexForInsertion(at: point)

        if let box = taskBox(near: index) {
            toggleTask(at: box)
            return
        }
        if event.modifierFlags.contains(.command), let url = link(near: index) {
            NSWorkspace.shared.open(url)
            return
        }
        super.mouseDown(with: event)
    }

    private func attribute(_ key: NSAttributedString.Key, near index: Int) -> Any? {
        guard let storage = textStorage else { return nil }
        // The insertion point can sit just after the clicked character.
        for i in [index, index - 1] where i >= 0 && i < storage.length {
            if let value = storage.attribute(key, at: i, effectiveRange: nil) { return value }
        }
        return nil
    }

    private func taskBox(near index: Int) -> Int? {
        attribute(.markStickTaskBox, near: index) as? Int
    }

    private func link(near index: Int) -> URL? {
        guard let string = attribute(.markStickURL, near: index) as? String else { return nil }
        return URL(string: string)
    }

    /// Flips `[ ]` ↔ `[x]` as a normal, undoable edit.
    private func toggleTask(at boxLocation: Int) {
        let mark = NSRange(location: boxLocation + 1, length: 1)
        guard let storage = textStorage, NSMaxRange(mark) <= storage.length else { return }
        let current = (storage.string as NSString).substring(with: mark)
        let replacement = current == " " ? "x" : " "
        if shouldChangeText(in: mark, replacementString: replacement) {
            storage.replaceCharacters(in: mark, with: replacement)
            didChangeText()
        }
    }
}
