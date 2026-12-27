import Foundation

/// Window and display state of a note, persisted in `state.json`.
struct NoteState: Codable, Sendable {
    var frame: CGRect
    /// Height to restore when a collapsed note is expanded.
    var expandedHeight: CGFloat
    var isCollapsed = false
    var isFloating = false
    var isTranslucent = false
    var color: NoteColor = .yellow
    /// Closed notes keep their file but have no window until reopened.
    var isOpen = true
    var createdAt = Date()
    /// When the text last changed; older state files fall back to `createdAt`.
    var modifiedAt = Date()

    init(frame: CGRect) {
        self.frame = frame
        self.expandedHeight = frame.height
    }

    // Decode leniently so older or hand-edited state files never lose notes.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        frame = try c.decode(CGRect.self, forKey: .frame)
        expandedHeight = try c.decodeIfPresent(CGFloat.self, forKey: .expandedHeight) ?? frame.height
        isCollapsed = try c.decodeIfPresent(Bool.self, forKey: .isCollapsed) ?? false
        isFloating = try c.decodeIfPresent(Bool.self, forKey: .isFloating) ?? false
        isTranslucent = try c.decodeIfPresent(Bool.self, forKey: .isTranslucent) ?? false
        color = (try? c.decodeIfPresent(NoteColor.self, forKey: .color)) ?? .yellow
        isOpen = try c.decodeIfPresent(Bool.self, forKey: .isOpen) ?? true
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        modifiedAt = try c.decodeIfPresent(Date.self, forKey: .modifiedAt) ?? createdAt
    }
}

/// A note: one Markdown file plus its window state.
@MainActor
final class Note {
    /// File name without the `.md` extension.
    let id: String
    var text: String
    var state: NoteState

    init(id: String, text: String, state: NoteState) {
        self.id = id
        self.text = text
        self.state = state
    }

    var isEmpty: Bool {
        text.isBlank
    }

    /// The first non-empty line, without Markdown markers — like Stickies, the first line is the title.
    var title: String {
        let line = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
        var title = line
            .replacingOccurrences(of: #"^(#{1,6}\s+|>\s*|[-*+]\s+(\[[ xX]\]\s+)?|\d+[.)]\s+)"#,
                                  with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(\*\*|__|~~|`)"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        if title.count > 60 { title = String(title.prefix(60)) + "…" }
        return title.isEmpty ? String(localized: "Untitled Note") : title
    }
}

extension String {
    /// Whether there is nothing but whitespace.
    var isBlank: Bool {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
