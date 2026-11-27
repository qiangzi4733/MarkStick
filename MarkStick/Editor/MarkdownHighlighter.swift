import AppKit

extension NSAttributedString.Key {
    /// Marks the `[ ]` / `[x]` box of a task list item; the value is the box's location (Int).
    static let markStickTaskBox = NSAttributedString.Key("MarkStickTaskBox")
    /// URL of a link, opened with ⌘-click.
    static let markStickURL = NSAttributedString.Key("MarkStickURL")
    /// A Markdown marker that is not drawn (live preview). The characters stay in the text.
    static let markStickHidden = NSAttributedString.Key("MarkStickHidden")
    /// Draw this character as another one (String), e.g. a list `-` as `•`.
    static let markStickGlyph = NSAttributedString.Key("MarkStickGlyph")
    /// A fenced code block; the value is the block's location (Int), so neighbors don't merge.
    static let markStickCodeBlock = NSAttributedString.Key("MarkStickCodeBlock")
    /// A hidden horizontal rule (or table separator) drawn as a line; the value is its location (Int).
    static let markStickRule = NSAttributedString.Key("MarkStickRule")
    /// A block quote drawn with a bar on its left (Bool).
    static let markStickQuote = NSAttributedString.Key("MarkStickQuote")
}

/// Styles Markdown in place: the source text never changes, only its attributes.
/// Markers are dimmed on the lines being edited (`revealing`) and hidden everywhere else,
/// so a note reads like formatted text while what you type is exactly what is saved.
@MainActor
enum MarkdownHighlighter {
    static var baseSize: CGFloat { Preferences.shared.fontSize }
    static var baseFont: NSFont { Preferences.shared.font(ofSize: baseSize) }
    static var codeFont: NSFont { .monospacedSystemFont(ofSize: baseSize - 1, weight: .regular) }

    static var baseAttributes: [NSAttributedString.Key: Any] {
        [.font: baseFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraphStyle]
    }

    private static let paragraphStyle: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 2
        return style
    }()

    private static func blockStyle(_ configure: (NSMutableParagraphStyle) -> Void) -> NSParagraphStyle {
        let style = paragraphStyle.mutableCopy() as! NSMutableParagraphStyle
        configure(style)
        return style
    }

    private static let markerColor = NSColor.tertiaryLabelColor
    private static let codeBackground = NSColor.quaternaryLabelColor.withAlphaComponent(0.35)

    /// Indent of code block and quote text from the left edge.
    static let blockIndent: CGFloat = 10

    // MARK: Patterns

    private static func regex(_ pattern: String, _ options: NSRegularExpression.Options = []) -> NSRegularExpression {
        // Patterns are literals; a failure here is a programming error.
        try! NSRegularExpression(pattern: pattern, options: options)
    }

    private static let fencedCode = regex(#"^[ \t]*```[^\n]*\n.*?(?:^[ \t]*```[ \t]*$|\z)"#, [.anchorsMatchLines, .dotMatchesLineSeparators])
    private static let inlineCode = regex(#"(`+)(?!`)(.+?)(?<!`)\1(?!`)"#)
    private static let heading = regex(#"^(#{1,6})[ \t]+(.*)$"#, .anchorsMatchLines)
    private static let quote = regex(#"^[ \t]*(>+)[ \t]?(.*)$"#, .anchorsMatchLines)
    private static let task = regex(#"^[ \t]*([-*+])[ \t]+(\[[ xX]\])(?=[ \t]|$)(.*)$"#, .anchorsMatchLines)
    private static let listMarker = regex(#"^[ \t]*([-*+]|\d+[.)])[ \t]+"#, .anchorsMatchLines)
    private static let bold = regex(#"(\*\*|__)(?=\S)(.+?)(?<=\S)\1"#)
    private static let italic = regex(#"(?<![\*_\w])([*_])(?=[^\s*_])(.+?)(?<=[^\s*_])\1(?![\*_\w])"#)
    private static let strike = regex(#"(~~)(?=\S)(.+?)(?<=\S)~~"#)
    private static let link = regex(#"\[([^\]\n]+)\]\(([^)\s]+)\)"#)
    private static let bareURL = regex(#"(?<![(<])\bhttps?://[^\s<>()\[\]]+"#)
    private static let rule = regex(#"^[ \t]*([-*_])([ \t]*\1){2,}[ \t]*$"#, .anchorsMatchLines)
    private static let tableSeparator = regex(#"^[ \t]*\|?[ \t]*:?-+:?[ \t]*(\|[ \t]*:?-+:?[ \t]*)+\|?[ \t]*$"#)

    // MARK: Styling

    /// - Parameter reveal: where markers stay visible (the lines being edited); `nil` hides them all.
    static func highlight(_ storage: NSTextStorage, revealing reveal: NSRange?) {
        let text = storage.string as NSString
        let full = NSRange(location: 0, length: text.length)
        storage.beginEditing()
        storage.setAttributes(baseAttributes, range: full)

        /// Markers of an element are shown while the element touches the revealed lines.
        func isShown(_ r: NSRange) -> Bool {
            guard let reveal else { return false }
            if reveal.length == 0 { return r.location <= reveal.location && reveal.location <= NSMaxRange(r) }
            return NSIntersectionRange(r, reveal).length > 0
        }
        /// Dims a marker where it is shown, hides it elsewhere.
        func marker(_ r: NSRange, of element: NSRange) {
            if isShown(element) { dim(storage, r) } else { hide(storage, r) }
        }

        // Code is styled first; nothing else is styled inside it.
        var protected: [NSRange] = []
        fencedCode.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let r = match?.range else { return }
            storage.addAttributes([
                .font: codeFont,
                .markStickCodeBlock: r.location,
                .paragraphStyle: blockStyle {
                    $0.firstLineHeadIndent = blockIndent
                    $0.headIndent = blockIndent
                    $0.tailIndent = -blockIndent / 2
                },
            ], range: r)
            // The opening fence line, and the closing one if the block is closed.
            let opening = text.lineRange(for: NSRange(location: r.location, length: 0))
            marker(trimmingNewline(opening, in: text), of: r)
            let closing = text.lineRange(for: NSRange(location: max(NSMaxRange(r) - 1, r.location), length: 0))
            if closing.location != opening.location,
               text.substring(with: closing).trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("```") {
                marker(trimmingNewline(closing, in: text), of: r)
            }
            protected.append(r)
        }
        func isProtected(_ r: NSRange) -> Bool {
            protected.contains { NSIntersectionRange($0, r).length > 0 }
        }
        inlineCode.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            let ticks = m.range(at: 1).length
            storage.addAttributes([.font: codeFont, .backgroundColor: codeBackground], range: m.range)
            marker(m.range(at: 1), of: m.range)
            marker(NSRange(location: NSMaxRange(m.range) - ticks, length: ticks), of: m.range)
            protected.append(m.range)
        }

        heading.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            let level = m.range(at: 1).length
            let scale: [CGFloat] = [1.7, 1.43, 1.21, 1.07, 1, 1]
            let font = Preferences.shared.font(ofSize: (baseSize * scale[level - 1]).rounded(), weight: .bold)
            storage.addAttribute(.font, value: font, range: m.range)
            // The `#`s and the space after them.
            marker(NSRange(location: m.range.location, length: m.range(at: 2).location - m.range.location), of: m.range)
        }

        rule.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            if isShown(m.range) {
                dim(storage, m.range)
            } else {
                hide(storage, m.range)
                storage.addAttribute(.markStickRule, value: m.range.location, range: m.range)
            }
            protected.append(m.range)
        }

        quote.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: m.range(at: 2))
            if isShown(m.range) {
                storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: m.range(at: 1))
            } else {
                // `>` and the space after it become a bar on the left.
                hide(storage, NSRange(location: m.range.location, length: m.range(at: 2).location - m.range.location))
                storage.addAttributes([
                    .markStickQuote: true,
                    .paragraphStyle: blockStyle {
                        $0.firstLineHeadIndent = blockIndent + 2
                        $0.headIndent = blockIndent + 2
                    },
                ], range: m.range)
            }
        }

        var taskLines: [Int] = []
        task.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            taskLines.append(m.range.location)
            let box = m.range(at: 2)
            let isDone = text.substring(with: box).lowercased() == "[x]"
            storage.addAttributes([
                .font: NSFont.monospacedSystemFont(ofSize: baseSize, weight: .bold),
                .foregroundColor: NSColor.controlAccentColor,
                .markStickTaskBox: box.location,
                .cursor: NSCursor.pointingHand,
            ], range: box)
            // The `- ` before the box.
            let bullet = m.range(at: 1)
            if isShown(m.range) {
                storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: bullet)
            } else {
                hide(storage, NSRange(location: bullet.location, length: box.location - bullet.location))
            }
            if isDone {
                storage.addAttributes([
                    .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                    .foregroundColor: NSColor.secondaryLabelColor,
                ], range: m.range(at: 3))
            }
        }

        listMarker.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range), !taskLines.contains(m.range.location) else { return }
            let bullet = m.range(at: 1)
            storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: bullet)
            if bullet.length == 1, !isShown(m.range) {
                storage.addAttribute(.markStickGlyph, value: "•", range: bullet)
            }
        }

        emphasis(storage, bold, trait: .boldFontMask, isProtected: isProtected, marker: marker)
        emphasis(storage, italic, trait: .italicFontMask, isProtected: isProtected, marker: marker)
        strike.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: m.range(at: 2))
            marker(m.range(at: 1), of: m.range)
            marker(NSRange(location: NSMaxRange(m.range) - 2, length: 2), of: m.range)
        }

        var linkRanges: [NSRange] = []
        link.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            let label = m.range(at: 1)
            if isShown(m.range) {
                dim(storage, m.range)
            } else {
                // Only the label shows: `[` and `](url)` are hidden.
                hide(storage, NSRange(location: m.range.location, length: 1))
                hide(storage, NSRange(location: NSMaxRange(label), length: NSMaxRange(m.range) - NSMaxRange(label)))
            }
            storage.addAttributes([
                .foregroundColor: NSColor.linkColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
            ], range: label)
            storage.addAttribute(.markStickURL, value: text.substring(with: m.range(at: 2)), range: m.range)
            linkRanges.append(m.range)
        }
        bareURL.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range),
                  !linkRanges.contains(where: { NSIntersectionRange($0, m.range).length > 0 }) else { return }
            storage.addAttributes([
                .foregroundColor: NSColor.linkColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .markStickURL: text.substring(with: m.range),
            ], range: m.range)
        }

        styleTables(storage, isProtected: isProtected, isShown: isShown)

        storage.endEditing()
    }

    // MARK: Tables

    /// Pipe tables: a header row, a `|---|---|` separator, then rows. The header is bold, pipes are
    /// dimmed, columns are lined up by adding space after each cell, and the separator becomes a line.
    private static func styleTables(_ storage: NSTextStorage, isProtected: (NSRange) -> Bool,
                                    isShown: (NSRange) -> Bool) {
        let text = storage.string as NSString
        var lines: [NSRange] = []
        text.enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: [.byLines, .substringNotRequired]) { _, range, _, _ in
            lines.append(range)
        }
        func isRow(_ r: NSRange) -> Bool {
            text.substring(with: r).trimmingCharacters(in: .whitespaces).hasPrefix("|") && !isProtected(r)
        }

        var i = 0
        while i + 1 < lines.count {
            let separator = lines[i + 1]
            guard isRow(lines[i]),
                  tableSeparator.firstMatch(in: storage.string, range: separator) != nil else { i += 1; continue }
            var rows = [lines[i]]
            var j = i + 2
            while j < lines.count, isRow(lines[j]) { rows.append(lines[j]); j += 1 }

            // Header in bold.
            storage.enumerateAttribute(.font, in: rows[0]) { value, range, _ in
                let font = value as? NSFont ?? baseFont
                storage.addAttribute(.font, value: NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask), range: range)
            }
            // Separator: dimmed while edited, otherwise a thin line.
            if isShown(separator) {
                dim(storage, separator)
            } else {
                hide(storage, separator)
                storage.addAttributes([
                    .markStickRule: separator.location,
                    .paragraphStyle: blockStyle { $0.minimumLineHeight = 8; $0.maximumLineHeight = 8; $0.lineSpacing = 0 },
                ], range: separator)
            }

            // Cells of each row, between pipes.
            var cellsByRow: [[NSRange]] = []
            for row in rows {
                var pipes: [Int] = []
                var escaped = false
                for k in row.location..<NSMaxRange(row) {
                    let c = text.character(at: k)
                    if c == 0x5C { escaped.toggle(); continue }           // backslash
                    if c == 0x7C, !escaped { pipes.append(k) }            // |
                    escaped = false
                }
                for p in pipes { dim(storage, NSRange(location: p, length: 1)) }
                var cells: [NSRange] = []
                for (a, b) in zip(pipes, pipes.dropFirst()) {
                    cells.append(NSRange(location: a + 1, length: b - a - 1))
                }
                cellsByRow.append(cells)
            }
            let columns = cellsByRow.map(\.count).max() ?? 0
            var widths = [CGFloat](repeating: 0, count: columns)
            let measured = cellsByRow.map { $0.map { visibleWidth(of: $0, in: storage) } }
            for row in measured { for (c, w) in row.enumerated() { widths[c] = max(widths[c], w) } }
            for (cells, row) in zip(cellsByRow, measured) {
                for (c, cell) in cells.enumerated() where cell.length > 0 {
                    let last = NSMaxRange(cell) - 1
                    let pad = widths[c] - row[c]
                    guard pad > 0.5, storage.attribute(.markStickHidden, at: last, effectiveRange: nil) == nil else { continue }
                    storage.addAttribute(.kern, value: pad, range: NSRange(location: last, length: 1))
                }
            }
            i = j
        }
    }

    private static func visibleWidth(of range: NSRange, in storage: NSTextStorage) -> CGFloat {
        var width: CGFloat = 0
        storage.enumerateAttributes(in: range) { attributes, sub, _ in
            guard attributes[.markStickHidden] == nil else { return }
            width += storage.attributedSubstring(from: sub).size().width
        }
        return width
    }

    // MARK: Helpers

    private static func trimmingNewline(_ range: NSRange, in text: NSString) -> NSRange {
        var r = range
        while r.length > 0, CharacterSet.newlines.contains(UnicodeScalar(text.character(at: NSMaxRange(r) - 1)) ?? " ") {
            r.length -= 1
        }
        return r
    }

    private static func dim(_ storage: NSTextStorage, _ range: NSRange) {
        guard range.location != NSNotFound, range.length > 0 else { return }
        storage.addAttribute(.foregroundColor, value: markerColor, range: range)
    }

    private static func hide(_ storage: NSTextStorage, _ range: NSRange) {
        guard range.location != NSNotFound, range.length > 0 else { return }
        storage.addAttribute(.markStickHidden, value: true, range: range)
    }

    private static func emphasis(_ storage: NSTextStorage, _ pattern: NSRegularExpression,
                                 trait: NSFontTraitMask, isProtected: (NSRange) -> Bool,
                                 marker: (NSRange, NSRange) -> Void) {
        let full = NSRange(location: 0, length: storage.length)
        pattern.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            let inner = m.range(at: 2)
            storage.enumerateAttribute(.font, in: inner) { value, range, _ in
                let font = value as? NSFont ?? baseFont
                storage.addAttribute(.font, value: NSFontManager.shared.convert(font, toHaveTrait: trait), range: range)
            }
            let length = m.range(at: 1).length
            marker(NSRange(location: m.range.location, length: length), m.range)
            marker(NSRange(location: NSMaxRange(m.range) - length, length: length), m.range)
        }
    }
}
