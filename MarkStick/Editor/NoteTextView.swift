import AppKit

/// The note editor: plain Markdown text, styled live, with clickable task boxes and ⌘-click links.
/// Return continues lists, tasks and quotes; Tab / Shift-Tab indent and outdent list items.
final class NoteTextView: NSTextView {
    /// Note commands (color, pin, collapse…) placed at the top of the right-click menu.
    var noteMenuItems: (() -> [NSMenuItem])?
    /// Called when a click or drag in the text ends.
    var onMouseUp: (() -> Void)?
    /// True while the mouse button is down in the text. Showing or hiding markers then would
    /// move text under the pointer and turn a click into a selection, so it waits for `onMouseUp`.
    private(set) var isTrackingMouse = false

    /// Hides and substitutes marker glyphs; the layout manager doesn't retain its delegate.
    private let glyphs = MarkdownGlyphs()

    /// Spaces added by Tab in a list.
    static let indentUnit = "    "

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

    /// Re-applies Markdown styling. Markers are shown in `revealing` and hidden elsewhere.
    func restyle(revealing reveal: NSRange?) {
        guard let storage = textStorage else { return }
        MarkdownHighlighter.highlight(storage, revealing: reveal)
        // Hidden markers are decided at glyph generation, so regenerate glyphs.
        let full = NSRange(location: 0, length: storage.length)
        layoutManager?.invalidateGlyphs(forCharacterRange: full, changeInLength: 0, actualCharacterRange: nil)
        layoutManager?.invalidateLayout(forCharacterRange: full, actualCharacterRange: nil)
        needsDisplay = true
        updateTypingAttributes()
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

        // TextKit 1: live preview hides marker glyphs through the layout manager.
        let textView = NoteTextView(usingTextLayoutManager: false)
        textView.layoutManager?.delegate = textView.glyphs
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

    // MARK: Mouse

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
        isTrackingMouse = true
        super.mouseDown(with: event)   // Returns when the mouse button is released.
        isTrackingMouse = false
        onMouseUp?()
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

    // MARK: Lists and indentation

    /// Return in a list item starts the next item (`- `, `2.`, `- [ ] `, `> `).
    /// Return in an empty item ends the list (or outdents it one level).
    override func insertNewline(_ sender: Any?) {
        guard !hasMarkedText(), let storage = textStorage else { return super.insertNewline(sender) }
        let text = storage.string as NSString
        let selection = selectedRange()
        let line = lineRangeWithoutNewline(at: selection.location, in: text)
        guard let item = ListItem(line: text.substring(with: line)),
              selection.location - line.location >= item.prefixLength else {
            return super.insertNewline(sender)
        }
        if item.isEmpty, selection.length == 0 {
            // An empty item: outdent it, or end the list by clearing the marker.
            let replacement = item.indent.isEmpty ? "" : String(outdented(text.substring(with: line)))
            replace(line, with: replacement, selecting: NSRange(location: line.location + (replacement as NSString).length, length: 0))
            return
        }
        insertText("\n" + item.nextPrefix, replacementRange: selection)
    }

    /// Tab indents the list item (or every selected line); elsewhere it types a tab.
    override func insertTab(_ sender: Any?) {
        guard !hasMarkedText(), let storage = textStorage else { return super.insertTab(sender) }
        let text = storage.string as NSString
        let selection = selectedRange()
        let spansLines = text.substring(with: selection).contains(where: \.isNewline)
        let line = lineRangeWithoutNewline(at: selection.location, in: text)
        guard spansLines || ListItem(line: text.substring(with: line)) != nil else {
            return super.insertTab(sender)
        }
        shiftLines(in: selection, indent: true)
    }

    /// Shift-Tab outdents the current or selected lines.
    override func insertBacktab(_ sender: Any?) {
        guard !hasMarkedText() else { return super.insertBacktab(sender) }
        shiftLines(in: selectedRange(), indent: false)
    }

    private func shiftLines(in selection: NSRange, indent: Bool) {
        guard let storage = textStorage else { return }
        let text = storage.string as NSString
        var block = text.lineRange(for: selection)
        // Don't take the line after a selection that ends right after a newline.
        if selection.length > 0, NSMaxRange(selection) == NSMaxRange(block), NSMaxRange(selection) < text.length {
            block = text.lineRange(for: NSRange(location: selection.location, length: selection.length - 1))
        }
        let lines = text.substring(with: block).components(separatedBy: "\n")
        var firstDelta = 0
        var totalDelta = 0
        let shifted = lines.enumerated().map { index, line -> String in
            // The empty piece after a trailing newline is not a line.
            if index == lines.count - 1, line.isEmpty, lines.count > 1 { return line }
            let result = indent ? Self.indentUnit + line : String(outdented(line))
            let delta = (result as NSString).length - (line as NSString).length
            if index == 0 { firstDelta = delta }
            totalDelta += delta
            return result
        }.joined(separator: "\n")
        guard totalDelta != 0 else { return }
        let start = max(block.location, selection.location + firstDelta)
        let end = max(start, NSMaxRange(selection) + totalDelta)
        replace(block, with: shifted, selecting: NSRange(location: start, length: selection.length == 0 ? 0 : end - start))
    }

    /// Removes one level of indentation: a tab, or up to four spaces.
    private func outdented(_ line: String) -> Substring {
        if line.hasPrefix("\t") { return line.dropFirst() }
        let spaces = line.prefix { $0 == " " }.count
        return line.dropFirst(min(spaces, Self.indentUnit.count))
    }

    /// An undoable replacement, followed by a new selection.
    private func replace(_ range: NSRange, with string: String, selecting selection: NSRange) {
        guard let storage = textStorage, shouldChangeText(in: range, replacementString: string) else { return }
        breakUndoCoalescing()
        storage.replaceCharacters(in: range, with: string)
        didChangeText()
        setSelectedRange(selection)
    }

    private func lineRangeWithoutNewline(at location: Int, in text: NSString) -> NSRange {
        var line = text.lineRange(for: NSRange(location: location, length: 0))
        while line.length > 0, CharacterSet.newlines.contains(UnicodeScalar(text.character(at: NSMaxRange(line) - 1)) ?? " ") {
            line.length -= 1
        }
        return line
    }

    // MARK: Block drawing

    /// Code block backgrounds, quote bars and horizontal rules, drawn behind the text.
    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard let storage = textStorage, let layoutManager, let textContainer else { return }
        let full = NSRange(location: 0, length: storage.length)
        let origin = textContainerOrigin
        let padding = textContainer.lineFragmentPadding

        func bounds(of range: NSRange) -> NSRect {
            // Hidden markers at the start get no glyph and can sit at the end of the line above.
            var range = range
            while range.length > 1, storage.attribute(.markStickHidden, at: range.location, effectiveRange: nil) != nil {
                range.location += 1
                range.length -= 1
            }
            let glyphRange = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            var union = NSRect.null
            layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { lineRect, _, _, _, _ in
                union = union.union(lineRect)
            }
            return union.isNull ? union : union.offsetBy(dx: origin.x, dy: origin.y)
        }

        storage.enumerateAttribute(.markStickCodeBlock, in: full) { value, range, _ in
            guard value != nil else { return }
            let box = bounds(of: range)
            guard !box.isNull, box.intersects(rect) else { return }
            let shape = NSRect(x: box.minX + padding - 2, y: box.minY, width: box.width - padding * 2 + 4, height: box.height)
            NSColor.labelColor.withAlphaComponent(0.07).setFill()
            NSBezierPath(roundedRect: shape, xRadius: 6, yRadius: 6).fill()
        }
        storage.enumerateAttribute(.markStickQuote, in: full) { value, range, _ in
            guard value != nil else { return }
            let box = bounds(of: range)
            guard !box.isNull, box.intersects(rect) else { return }
            NSColor.labelColor.withAlphaComponent(0.22).setFill()
            NSBezierPath(roundedRect: NSRect(x: box.minX + padding, y: box.minY + 1, width: 3, height: box.height - 2),
                         xRadius: 1.5, yRadius: 1.5).fill()
        }
        let text = storage.string as NSString
        storage.enumerateAttribute(.markStickRule, in: full) { value, range, _ in
            guard value != nil else { return }
            // A rule has no visible glyphs; its line is the line of its newline.
            let line = text.lineRange(for: range)
            var box = NSRect.null
            if NSMaxRange(line) > NSMaxRange(range) {
                let glyph = layoutManager.glyphIndexForCharacter(at: NSMaxRange(line) - 1)
                box = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
                    .offsetBy(dx: origin.x, dy: origin.y)
            } else if !layoutManager.extraLineFragmentRect.isEmpty {
                box = layoutManager.extraLineFragmentRect.offsetBy(dx: origin.x, dy: origin.y)
            }
            guard !box.isNull, box.intersects(rect) else { return }
            NSColor.labelColor.withAlphaComponent(0.2).setFill()
            NSRect(x: box.minX + padding, y: (box.midY - 0.5).rounded(), width: box.width - padding * 2, height: 1).fill()
        }
    }
}

/// A list, task or quote line, as far as Return and Tab care.
struct ListItem {
    let indent: String
    /// Everything before the item's text, e.g. `  - [ ] `.
    let prefixLength: Int
    /// The prefix for the next item: same indent, next number, an unchecked box.
    let nextPrefix: String
    /// True when the item has no text yet.
    let isEmpty: Bool

    private static let list = try! NSRegularExpression(
        pattern: #"^([ \t]*)(?:([-*+])|(\d{1,9})([.)]))([ \t]+)(\[[ xX]\](?:[ \t]+|$))?"#)
    private static let quote = try! NSRegularExpression(pattern: #"^([ \t]*)(>+[ \t]?)"#)

    init?(line: String) {
        let ns = line as NSString
        let range = NSRange(location: 0, length: ns.length)
        func group(_ m: NSTextCheckingResult, _ i: Int) -> String? {
            m.range(at: i).location == NSNotFound ? nil : ns.substring(with: m.range(at: i))
        }
        if let m = Self.list.firstMatch(in: line, range: range) {
            indent = group(m, 1) ?? ""
            let spacing = group(m, 5) ?? " "
            let marker: String
            if let bullet = group(m, 2) {
                marker = bullet
            } else {
                let number = Int(group(m, 3) ?? "") ?? 0
                marker = "\(number + 1)\(group(m, 4) ?? ".")"
            }
            let box = group(m, 6) != nil ? "[ ] " : ""
            nextPrefix = indent + marker + spacing + box
            prefixLength = m.range.length
        } else if let m = Self.quote.firstMatch(in: line, range: range) {
            indent = group(m, 1) ?? ""
            nextPrefix = indent + (group(m, 2) ?? "> ")
            prefixLength = m.range.length
        } else {
            return nil
        }
        isEmpty = ns.substring(from: prefixLength).trimmingCharacters(in: .whitespaces).isEmpty
    }
}

/// Live preview at the glyph level: hidden markers get no glyph (they take no space),
/// and list bullets are drawn as `•`. The text itself is never changed.
final class MarkdownGlyphs: NSObject, NSLayoutManagerDelegate {
    func layoutManager(_ layoutManager: NSLayoutManager,
                       shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
                       properties props: UnsafePointer<NSLayoutManager.GlyphProperty>,
                       characterIndexes charIndexes: UnsafePointer<Int>,
                       font aFont: NSFont,
                       forGlyphRange glyphRange: NSRange) -> Int {
        guard let storage = layoutManager.textStorage else { return 0 }
        let count = glyphRange.length
        var newGlyphs: [CGGlyph]?
        var newProps: [NSLayoutManager.GlyphProperty]?
        for i in 0..<count {
            let index = charIndexes[i]
            guard index < storage.length else { continue }
            if storage.attribute(.markStickHidden, at: index, effectiveRange: nil) != nil {
                if newProps == nil { newProps = Array(UnsafeBufferPointer(start: props, count: count)) }
                newProps?[i] = .null
            } else if let substitute = storage.attribute(.markStickGlyph, at: index, effectiveRange: nil) as? String,
                      let font = storage.attribute(.font, at: index, effectiveRange: nil) as? NSFont {
                var characters = Array(substitute.utf16.prefix(1))
                var glyph: CGGlyph = 0
                if CTFontGetGlyphsForCharacters(font as CTFont, &characters, &glyph, 1), glyph != 0 {
                    if newGlyphs == nil { newGlyphs = Array(UnsafeBufferPointer(start: glyphs, count: count)) }
                    newGlyphs?[i] = glyph
                }
            }
        }
        guard newGlyphs != nil || newProps != nil else { return 0 }
        let finalGlyphs = newGlyphs ?? Array(UnsafeBufferPointer(start: glyphs, count: count))
        let finalProps = newProps ?? Array(UnsafeBufferPointer(start: props, count: count))
        layoutManager.setGlyphs(finalGlyphs, properties: finalProps, characterIndexes: charIndexes,
                                font: aFont, forGlyphRange: glyphRange)
        return count
    }
}
