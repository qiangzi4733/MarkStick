import AppKit

extension NSAttributedString.Key {
    /// Marks the `[ ]` / `[x]` box of a task list item; the value is the box's location (Int).
    static let markStickTaskBox = NSAttributedString.Key("MarkStickTaskBox")
    /// URL of a link, opened with ⌘-click.
    static let markStickURL = NSAttributedString.Key("MarkStickURL")
}

/// Styles Markdown in place: the source text never changes, only its attributes.
/// Syntax markers stay visible but dimmed, so what you type is exactly what is saved.
@MainActor
enum MarkdownHighlighter {
    static let baseSize: CGFloat = 14
    static var baseFont: NSFont { .systemFont(ofSize: baseSize) }
    static var codeFont: NSFont { .monospacedSystemFont(ofSize: baseSize - 1, weight: .regular) }

    static var baseAttributes: [NSAttributedString.Key: Any] {
        [.font: baseFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraphStyle]
    }

    private static let paragraphStyle: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 2
        return style
    }()

    private static let markerColor = NSColor.tertiaryLabelColor
    private static let codeBackground = NSColor.quaternaryLabelColor.withAlphaComponent(0.35)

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

    // MARK: Styling

    static func highlight(_ storage: NSTextStorage) {
        let text = storage.string as NSString
        let full = NSRange(location: 0, length: text.length)
        storage.beginEditing()
        storage.setAttributes(baseAttributes, range: full)

        // Code is styled first; nothing else is styled inside it.
        var protected: [NSRange] = []
        fencedCode.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let r = match?.range else { return }
            storage.addAttributes([.font: codeFont, .backgroundColor: codeBackground], range: r)
            protected.append(r)
        }
        func isProtected(_ r: NSRange) -> Bool {
            protected.contains { NSIntersectionRange($0, r).length > 0 }
        }
        inlineCode.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            storage.addAttributes([.font: codeFont, .backgroundColor: codeBackground], range: m.range)
            dim(storage, m.range(at: 1))
            dim(storage, NSRange(location: NSMaxRange(m.range) - m.range(at: 1).length, length: m.range(at: 1).length))
            protected.append(m.range)
        }

        heading.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            let level = m.range(at: 1).length
            let sizes: [CGFloat] = [24, 20, 17, 15, 14, 14]
            storage.addAttribute(.font, value: NSFont.systemFont(ofSize: sizes[level - 1], weight: .bold), range: m.range)
            dim(storage, m.range(at: 1))
        }

        rule.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            dim(storage, m.range)
        }

        quote.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: m.range(at: 2))
            storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: m.range(at: 1))
        }

        listMarker.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: m.range(at: 1))
        }

        task.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            let box = m.range(at: 2)
            let isDone = text.substring(with: box).lowercased() == "[x]"
            storage.addAttributes([
                .font: NSFont.monospacedSystemFont(ofSize: baseSize, weight: .bold),
                .foregroundColor: NSColor.controlAccentColor,
                .markStickTaskBox: box.location,
                .cursor: NSCursor.pointingHand,
            ], range: box)
            if isDone {
                storage.addAttributes([
                    .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                    .foregroundColor: NSColor.secondaryLabelColor,
                ], range: m.range(at: 3))
            }
        }

        emphasis(storage, bold, trait: .boldFontMask, isProtected: isProtected)
        emphasis(storage, italic, trait: .italicFontMask, isProtected: isProtected)
        strike.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: m.range(at: 2))
            dim(storage, m.range(at: 1))
            dim(storage, NSRange(location: NSMaxRange(m.range) - 2, length: 2))
        }

        var linkRanges: [NSRange] = []
        link.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            dim(storage, m.range)
            storage.addAttributes([
                .foregroundColor: NSColor.linkColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
            ], range: m.range(at: 1))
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

        storage.endEditing()
    }

    private static func dim(_ storage: NSTextStorage, _ range: NSRange) {
        guard range.location != NSNotFound, range.length > 0 else { return }
        storage.addAttribute(.foregroundColor, value: markerColor, range: range)
    }

    private static func emphasis(_ storage: NSTextStorage, _ pattern: NSRegularExpression,
                                 trait: NSFontTraitMask, isProtected: (NSRange) -> Bool) {
        let full = NSRange(location: 0, length: storage.length)
        pattern.enumerateMatches(in: storage.string, range: full) { match, _, _ in
            guard let m = match, !isProtected(m.range) else { return }
            let inner = m.range(at: 2)
            storage.enumerateAttribute(.font, in: inner) { value, range, _ in
                let font = value as? NSFont ?? baseFont
                storage.addAttribute(.font, value: NSFontManager.shared.convert(font, toHaveTrait: trait), range: range)
            }
            let marker = m.range(at: 1).length
            dim(storage, NSRange(location: m.range.location, length: marker))
            dim(storage, NSRange(location: NSMaxRange(m.range) - marker, length: marker))
        }
    }
}
