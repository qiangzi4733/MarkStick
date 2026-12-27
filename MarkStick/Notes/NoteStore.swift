import AppKit
import os

/// Loads and saves notes: one `.md` file per note in `Notes/`, window state in `state.json`.
@MainActor
final class NoteStore {
    /// Posted when a note is added, removed, edited or changes state (for the All Notes window).
    static let didChangeNotification = Notification.Name("MarkStickNoteStoreDidChange")

    private(set) var notes: [Note] = []

    let notesURL: URL
    /// Where the `markstick` tool reaches the app. Next to the notes, so a test folder gets its own.
    let automationSocketURL: URL
    private let stateURL: URL
    private let fileManager = FileManager.default
    private let logger = Logger(subsystem: "io.github.qiangzi4733.MarkStick", category: "NoteStore")
    private var pendingTextSaves: [String: Task<Void, Never>] = [:]
    private var pendingStateSave: Task<Void, Never>?

    init(rootURL: URL = NoteStore.defaultRootURL) {
        notesURL = rootURL.appendingPathComponent("Notes", isDirectory: true)
        stateURL = rootURL.appendingPathComponent("state.json")
        automationSocketURL = rootURL.appendingPathComponent(AutomationCoding.socketName)
    }

    static var defaultRootURL: URL {
        #if DEBUG
        // For testing without touching real notes: `-MarkStickDataFolder /some/folder`.
        if let path = UserDefaults.standard.string(forKey: "MarkStickDataFolder") {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        #endif
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MarkStick", isDirectory: true)
    }

    // MARK: Loading

    func load() {
        do {
            try fileManager.createDirectory(at: notesURL, withIntermediateDirectories: true)
        } catch {
            logger.error("Cannot create notes folder: \(error.localizedDescription)")
        }

        var states: [String: NoteState] = [:]
        if let data = try? Data(contentsOf: stateURL) {
            do {
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                states = try decoder.decode([String: NoteState].self, from: data)
            } catch {
                logger.error("Cannot read state.json, using defaults: \(error.localizedDescription)")
            }
        }

        let files = (try? fileManager.contentsOfDirectory(at: notesURL, includingPropertiesForKeys: nil)) ?? []
        var loaded: [Note] = []
        var offset = 0
        for url in files where url.pathExtension.lowercased() == "md" {
            let id = url.deletingPathExtension().lastPathComponent
            guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                logger.error("Cannot read \(url.lastPathComponent)")
                continue
            }
            // A .md file added by hand gets a default window.
            let state = states[id] ?? NoteState(frame: Self.defaultFrame(offset: offset))
            if states[id] == nil { offset += 1 }
            loaded.append(Note(id: id, text: text, state: state))
        }
        notes = loaded.sorted { $0.state.createdAt < $1.state.createdAt }
    }

    // MARK: Changes

    func createNote(frame: CGRect, color: NoteColor = .yellow, text: String = "") -> Note {
        var state = NoteState(frame: frame)
        state.color = color
        let note = Note(id: UUID().uuidString, text: text, state: state)
        notes.append(note)
        saveText(of: note)
        saveState()
        changed()
        return note
    }

    private func changed() {
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }

    /// Saves the note's text after a short pause, so typing doesn't write on every keystroke.
    func textDidChange(_ note: Note) {
        note.state.modifiedAt = Date()
        stateDidChange()
        pendingTextSaves[note.id]?.cancel()
        pendingTextSaves[note.id] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.saveText(of: note)
        }
    }

    func stateDidChange() {
        changed()
        pendingStateSave?.cancel()
        pendingStateSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.saveState()
        }
    }

    /// Moves the note's file to the Trash, so a deleted note can still be recovered.
    func delete(_ note: Note) {
        pendingTextSaves[note.id]?.cancel()
        pendingTextSaves[note.id] = nil
        let url = fileURL(for: note)
        if fileManager.fileExists(atPath: url.path) {
            do {
                if note.isEmpty {
                    try fileManager.removeItem(at: url)
                } else {
                    try fileManager.trashItem(at: url, resultingItemURL: nil)
                }
            } catch {
                logger.error("Cannot delete \(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
        notes.removeAll { $0 === note }
        saveState()
        changed()
    }

    /// Writes everything still pending. Called before quitting.
    func flush() {
        for (id, task) in pendingTextSaves {
            task.cancel()
            if let note = notes.first(where: { $0.id == id }) { saveText(of: note) }
        }
        pendingTextSaves.removeAll()
        pendingStateSave?.cancel()
        saveState()
    }

    // MARK: Writing

    private func fileURL(for note: Note) -> URL {
        notesURL.appendingPathComponent(note.id).appendingPathExtension("md")
    }

    private func saveText(of note: Note) {
        pendingTextSaves[note.id] = nil
        guard notes.contains(where: { $0 === note }) else { return }
        do {
            try note.text.write(to: fileURL(for: note), atomically: true, encoding: .utf8)
        } catch {
            logger.error("Cannot save note \(note.id): \(error.localizedDescription)")
        }
    }

    private func saveState() {
        pendingStateSave = nil
        let states = Dictionary(uniqueKeysWithValues: notes.map { ($0.id, $0.state) })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        do {
            try encoder.encode(states).write(to: stateURL, options: .atomic)
        } catch {
            logger.error("Cannot save state.json: \(error.localizedDescription)")
        }
    }

    static func defaultFrame(offset: Int = 0) -> CGRect {
        let visible = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let size = Preferences.shared.noteSize.size
        let step = CGFloat(offset % 10) * 24
        return CGRect(x: visible.minX + 60 + step,
                      y: visible.maxY - 60 - size.height - step,
                      width: size.width, height: size.height)
    }
}
