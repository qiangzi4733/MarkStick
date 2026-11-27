import AppKit
import UniformTypeIdentifiers

/// Export to Markdown or plain text, and import of text files as new notes.
@MainActor
enum NoteExporter {
    enum Format: Int, CaseIterable {
        case markdown, plainText

        var displayName: String {
            switch self {
            case .markdown: String(localized: "Markdown (.md)")
            case .plainText: String(localized: "Plain Text (.txt)")
            }
        }

        var type: UTType {
            switch self {
            case .markdown: UTType(filenameExtension: "md") ?? .plainText
            case .plainText: .plainText
            }
        }

        var fileExtension: String { self == .markdown ? "md" : "txt" }

        @MainActor func contents(of note: Note) -> String {
            self == .markdown ? note.text : PlainText.from(markdown: note.text)
        }
    }

    static var importTypes: [UTType] {
        [UTType(filenameExtension: "md"), UTType(filenameExtension: "markdown"), .plainText].compactMap { $0 }
    }

    /// A file name for the note, from its title.
    static func fileName(for note: Note) -> String {
        let title = note.isEmpty ? String(localized: "Untitled Note") : note.title
        let cleaned = title.replacingOccurrences(of: "…", with: "")
            .components(separatedBy: CharacterSet(charactersIn: "/:\\\0")).joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        return cleaned.isEmpty ? String(localized: "Untitled Note") : String(cleaned.prefix(80))
    }

    /// Asks where to save the note, as Markdown or plain text.
    static func export(_ note: Note, from window: NSWindow?) {
        let panel = NSSavePanel()
        panel.title = String(localized: "Export Note")
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        let picker = FormatPicker(panel: panel, baseName: fileName(for: note))
        panel.accessoryView = picker.view
        picker.apply(.markdown)

        let finish: (NSApplication.ModalResponse) -> Void = { response in
            _ = picker // Keep the picker alive while the panel is open.
            guard response == .OK, let url = panel.url else { return }
            do {
                try picker.format.contents(of: note).write(to: url, atomically: true, encoding: .utf8)
            } catch {
                NSAlert(error: error).runModal()
            }
        }
        if let window {
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else {
            finish(panel.runModal())
        }
    }

    /// Saves every note as a Markdown file in a folder the user picks.
    static func exportAll(_ notes: [Note]) {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Export All Notes")
        panel.prompt = String(localized: "Export")
        panel.message = String(localized: "Choose a folder. Each note is saved as a Markdown file.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        var used = Set<String>()
        do {
            for note in notes where !note.isEmpty {
                let base = fileName(for: note)
                var name = base
                var n = 2
                while used.contains(name.lowercased())
                        || FileManager.default.fileExists(atPath: folder.appendingPathComponent(name + ".md").path) {
                    name = "\(base) \(n)"
                    n += 1
                }
                used.insert(name.lowercased())
                try note.text.write(to: folder.appendingPathComponent(name + ".md"), atomically: true, encoding: .utf8)
            }
            NSWorkspace.shared.activateFileViewerSelecting([folder])
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    /// Asks for Markdown or text files and returns their contents.
    static func chooseFilesToImport() -> [String] {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Import Notes")
        panel.prompt = String(localized: "Import")
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = importTypes
        guard panel.runModal() == .OK else { return [] }
        var texts: [String] = []
        for url in panel.urls {
            do {
                texts.append(try String(contentsOf: url, encoding: .utf8))
            } catch {
                NSAlert(error: error).runModal()
            }
        }
        return texts
    }
}

/// The save panel's format pop-up; keeps the file extension in step with the format.
@MainActor
private final class FormatPicker: NSObject {
    let view: NSView
    private(set) var format: NoteExporter.Format = .markdown
    private weak var panel: NSSavePanel?
    private let popUp = NSPopUpButton()

    init(panel: NSSavePanel, baseName: String) {
        self.panel = panel
        let label = NSTextField(labelWithString: String(localized: "Format:"))
        let stack = NSStackView(views: [label, popUp])
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 20, bottom: 10, right: 20)
        view = stack
        super.init()
        panel.nameFieldStringValue = baseName
        for format in NoteExporter.Format.allCases { popUp.addItem(withTitle: format.displayName) }
        popUp.target = self
        popUp.action = #selector(formatChanged)
    }

    @objc private func formatChanged() {
        apply(NoteExporter.Format(rawValue: popUp.indexOfSelectedItem) ?? .markdown)
    }

    func apply(_ format: NoteExporter.Format) {
        self.format = format
        popUp.selectItem(at: format.rawValue)
        guard let panel else { return }
        panel.allowedContentTypes = [format.type]
        let name = (panel.nameFieldStringValue as NSString).deletingPathExtension
        panel.nameFieldStringValue = name + "." + format.fileExtension
    }
}

/// Markdown to readable plain text: markers removed, bullets and boxes drawn as symbols.
enum PlainText {
    private static func regex(_ pattern: String, _ options: NSRegularExpression.Options = .anchorsMatchLines) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: options)
    }

    private static let rules: [(NSRegularExpression, String)] = [
        (regex(#"^[ \t]*```.*$\n?"#), ""),                                   // code fences
        (regex(#"^(#{1,6})[ \t]+"#), ""),                                    // headings
        (regex(#"^([ \t]*)>+[ \t]?"#), "$1"),                                // quotes
        (regex(#"^([ \t]*)[-*+][ \t]+\[[xX]\][ \t]?"#), "$1☑ "),             // done tasks
        (regex(#"^([ \t]*)[-*+][ \t]+\[ \][ \t]?"#), "$1☐ "),               // open tasks
        (regex(#"^([ \t]*)[-*+][ \t]+"#), "$1• "),                           // bullets
        (regex(#"^[ \t]*\|?[ \t]*:?-+:?[ \t]*(\|[ \t]*:?-+:?[ \t]*)+\|?[ \t]*$\n?"#), ""), // table separators
        (regex(#"^[ \t]*([-*_])([ \t]*\1){2,}[ \t]*$"#), "————————"),        // rules
        (regex(#"!?\[([^\]\n]+)\]\(([^)\s]+)\)"#), "$1 ($2)"),               // links
        (regex(#"(\*\*|__)(?=\S)(.+?)(?<=\S)\1"#), "$2"),                    // bold
        (regex(#"(?<![\*_\w])([*_])(?=[^\s*_])(.+?)(?<=[^\s*_])\1(?![\*_\w])"#), "$2"), // italic
        (regex(#"~~(?=\S)(.+?)(?<=\S)~~"#), "$1"),                           // strikethrough
        (regex(#"(`+)(?!`)(.+?)(?<!`)\1(?!`)"#), "$2"),                      // inline code
    ]

    static func from(markdown: String) -> String {
        var text = markdown
        for (pattern, template) in rules {
            text = pattern.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length),
                                                    withTemplate: template)
        }
        return text
    }
}
