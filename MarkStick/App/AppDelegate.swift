import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = NoteStore()
    private var controllers: [String: NoteWindowController] = [:]
    private var closedNotesMenu: NSMenu?
    private lazy var overview: NotesOverviewController = {
        let controller = NotesOverviewController(store: store)
        controller.delegate = self
        return controller
    }()
    private lazy var preferencesWindow = PreferencesWindowController()
    private var automationServer: AutomationServer?

    // MARK: Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menus = MainMenu.build()
        NSApp.mainMenu = menus.main
        NSApp.windowsMenu = menus.window
        NSApp.helpMenu = menus.help
        closedNotesMenu = menus.closedNotes
        closedNotesMenu?.delegate = self

        store.load()
        for note in store.notes where note.state.isOpen {
            open(note, makeKey: false)
        }
        // Opened by the `markstick` tool: don't take focus or add an empty note.
        if !UserDefaults.standard.bool(forKey: AutomationAccess.backgroundLaunchKey) {
            if controllers.isEmpty {
                newNote(nil)
            }
            NSApp.activate()
        }
        updateAutomation()
        NotificationCenter.default.addObserver(self, selector: #selector(updateAutomation),
                                               name: Preferences.didChangeNotification, object: nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        automationServer?.stop()
        store.flush()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Clicking the Dock icon with no notes on screen starts a new one.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag && controllers.isEmpty {
            newNote(nil)
        }
        return true
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(withTitle: String(localized: "New Note"), action: #selector(newNote(_:)), keyEquivalent: "")
        menu.addItem(withTitle: String(localized: "All Notes"), action: #selector(showAllNotes(_:)), keyEquivalent: "")
        return menu
    }

    // MARK: Notes

    @objc func newNote(_ sender: Any?) {
        createNote(text: "")
    }

    @discardableResult
    private func createNote(text: String, makeKey: Bool = true) -> Note {
        let color = Preferences.shared.defaultColor ?? keyNoteController?.note.state.color ?? .yellow
        let note = store.createNote(frame: nextNoteFrame(), color: color, text: text)
        open(note, makeKey: makeKey)
        return note
    }

    @objc func showAllNotes(_ sender: Any?) {
        overview.showWindowAndFocusSearch()
    }

    @objc func showPreferences(_ sender: Any?) {
        preferencesWindow.present()
    }

    @objc func importNotes(_ sender: Any?) {
        for text in NoteExporter.chooseFilesToImport() {
            createNote(text: text)
        }
    }

    @objc func exportAllNotes(_ sender: Any?) {
        NoteExporter.exportAll(store.notes)
    }

    /// Lays out the open notes in rows from the top-left of the screen, so every note can be seen.
    @objc func arrangeNotes(_ sender: Any?) {
        guard let visible = NSScreen.main?.visibleFrame else { return }
        let gap: CGFloat = 12
        var x = visible.minX + gap
        var top = visible.maxY - gap
        var rowHeight: CGFloat = 0
        let open = store.notes.compactMap { controllers[$0.id] }
        for controller in open {
            guard let frame = controller.window?.frame else { continue }
            if x + frame.width > visible.maxX - gap, x > visible.minX + gap {
                x = visible.minX + gap
                top -= rowHeight + gap
                rowHeight = 0
            }
            // Once the screen is full, the rest cascade from the top-left again.
            if top - frame.height < visible.minY {
                top = visible.maxY - gap - 24
                x = visible.minX + gap + 24
            }
            controller.move(to: CGRect(x: x, y: top - frame.height, width: frame.width, height: frame.height))
            x += frame.width + gap
            rowHeight = max(rowHeight, frame.height)
        }
    }

    @objc func reopenNote(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let note = store.notes.first(where: { $0.id == id }) else { return }
        note.state.isOpen = true
        store.stateDidChange()
        open(note, makeKey: true)
    }

    @objc func reopenAllNotes(_ sender: Any?) {
        for note in store.notes where !note.state.isOpen {
            note.state.isOpen = true
            open(note, makeKey: false)
        }
        store.stateDidChange()
    }

    private func open(_ note: Note, makeKey: Bool) {
        let controller = controllers[note.id] ?? {
            let controller = NoteWindowController(note: note, store: store)
            controller.delegate = self
            controllers[note.id] = controller
            return controller
        }()
        controller.show(makeKey: makeKey)
    }

    private var keyNoteController: NoteWindowController? {
        NSApp.keyWindow?.windowController as? NoteWindowController
    }

    /// A new note goes to the first free spot on the screen, starting from the corner chosen in
    /// Settings and filling a column (like Stickies) or a row at a time, so it doesn't cover
    /// other notes or desktop widgets. When the screen is full, it cascades from the current note.
    private func nextNoteFrame() -> CGRect {
        let size = Preferences.shared.noteSize.size
        let placement = Preferences.shared.notePlacement
        let byColumns = Preferences.shared.noteFlow == .columns
        let screen = keyNoteController?.window?.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let gap: CGFloat = 12
        let margin: CGFloat = 24
        let step: CGFloat = 20

        // Search in a normalized space: the chosen corner is the origin, both axes point into
        // the screen, `u` runs along a column or row and `v` moves to the next one.
        func normalize(_ rect: CGRect) -> CGRect {
            let x = placement.startsAtLeft ? rect.minX - visible.minX : visible.maxX - rect.maxX
            let y = placement.startsAtTop ? visible.maxY - rect.maxY : rect.minY - visible.minY
            return byColumns ? CGRect(x: y, y: x, width: rect.height, height: rect.width)
                             : CGRect(x: x, y: y, width: rect.width, height: rect.height)
        }
        func screenFrame(u: CGFloat, v: CGFloat) -> CGRect {
            let (x, y) = byColumns ? (v, u) : (u, v)
            return CGRect(x: placement.startsAtLeft ? visible.minX + x : visible.maxX - x - size.width,
                          y: placement.startsAtTop ? visible.maxY - y - size.height : visible.minY + y,
                          width: size.width, height: size.height)
        }

        let notes = controllers.values.compactMap { $0.window?.isVisible == true ? $0.window?.frame : nil }
        let occupied = (notes + Self.desktopWidgetFrames(on: screen))
            .map { normalize($0.insetBy(dx: -gap, dy: -gap)) }
        let length = byColumns ? CGSize(width: size.height, height: size.width) : size
        let space = byColumns ? CGSize(width: visible.height, height: visible.width) : visible.size

        var v = margin
        while v + length.height <= space.height - margin {
            var u = margin
            // Nothing fits in this column or row until past the nearest note that blocked it.
            var nextV = CGFloat.greatestFiniteMagnitude
            while u + length.width <= space.width - margin {
                let candidate = CGRect(x: u, y: v, width: length.width, height: length.height)
                guard let blocker = occupied.first(where: { $0.intersects(candidate) }) else {
                    return screenFrame(u: u, v: v)
                }
                u = max(u + step, blocker.maxX)
                nextV = min(nextV, blocker.maxY)
            }
            v = max(v + step, nextV == .greatestFiniteMagnitude ? v + step : nextV)
        }

        // No free spot: cascade from the current note by a clearly visible offset.
        let offset: CGFloat = 40
        let dx = placement.startsAtLeft ? offset : -offset
        let dy = placement.startsAtTop ? -offset : offset
        if let current = keyNoteController?.window?.frame {
            let frame = CGRect(x: current.minX + dx, y: current.maxY + dy - size.height,
                               width: size.width, height: size.height)
            if visible.contains(frame) { return frame }
        }
        let n = CGFloat(controllers.count % 8)
        return screenFrame(u: margin, v: margin).offsetBy(dx: n * dx, dy: n * dy)
    }

    /// Frames of desktop widgets on `screen`, in screen coordinates. Widgets are windows below
    /// the normal window level that cover only part of the screen (unlike the wallpaper and the
    /// desktop icons layer). Reading window bounds needs no extra permission.
    private static func desktopWidgetFrames(on screen: NSScreen?) -> [CGRect] {
        guard let screen, let primary = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID)
                as? [[String: Any]] else { return [] }
        let screenArea = screen.frame.width * screen.frame.height
        return list.compactMap { info in
            guard let layer = info[kCGWindowLayer as String] as? Int, layer < 0,
                  let owner = info[kCGWindowOwnerName as String] as? String,
                  owner != "Window Server", owner != "Dock",
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds) else { return nil }
            // Window bounds are top-left based on the primary screen; flip to AppKit coordinates.
            let frame = CGRect(x: rect.minX, y: primary.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
            guard frame.width * frame.height < screenArea / 2, screen.frame.intersects(frame) else { return nil }
            return frame
        }
    }
}

extension AppDelegate: NoteWindowControllerDelegate {
    func noteWindowControllerDidClose(_ controller: NoteWindowController) {
        controllers[controller.note.id] = nil
        if let window = controller.window { NSApp.removeWindowsItem(window) }
    }

    func noteWindowControllerDidDelete(_ controller: NoteWindowController) {
        noteWindowControllerDidClose(controller)
        store.delete(controller.note)
    }
}

extension AppDelegate: NotesOverviewDelegate {
    func overviewDidRequestShow(_ note: Note) {
        if !note.state.isOpen {
            note.state.isOpen = true
            store.stateDidChange()
        }
        open(note, makeKey: true)
        controllers[note.id]?.reveal()
    }

    func overviewDidRequestDelete(_ note: Note) {
        if let controller = controllers[note.id] {
            controller.deleteNote(nil)
            return
        }
        if !note.isEmpty {
            let alert = NSAlert()
            alert.messageText = String(localized: "Delete “\(note.title)”?")
            alert.informativeText = String(localized: "The note will be moved to the Trash.")
            alert.addButton(withTitle: String(localized: "Move to Trash"))
            alert.addButton(withTitle: String(localized: "Cancel"))
            alert.buttons[0].hasDestructiveAction = true
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        store.delete(note)
    }

    func overviewDidRequestExport(_ note: Note) {
        NoteExporter.export(note, from: overview.window)
    }
}

/// Requests from the `markstick` tool. Everything goes through the store and the open windows,
/// so the app stays the only writer of the notes folder.
extension AppDelegate {
    /// Listens only while Settings allow it.
    @objc private func updateAutomation() {
        guard Preferences.shared.automationAccess != .off else {
            automationServer?.stop()
            automationServer = nil
            return
        }
        guard automationServer == nil else { return }
        let server = AutomationServer(socketURL: store.automationSocketURL) { [weak self] request in
            self?.handle(request) ?? .failure("MarkStick is quitting.")
        }
        if server.start() { automationServer = server }
    }

    private func handle(_ request: AutomationRequest) -> AutomationResponse {
        let access = Preferences.shared.automationAccess
        guard access != .off else { return .failure("AI agent access is off in MarkStick's settings.") }
        guard access == .readWrite || !request.method.changesNotes else {
            return .failure("MarkStick is set to read-only for AI agents. Only the user can change this, in MarkStick's settings.")
        }
        switch request.method {
        case .list:
            return AutomationResponse(notes: store.notes.map(Self.info))
        case .search:
            return search(request.query ?? "")
        case .create:
            guard let text = request.text, !text.isBlank else { return .failure("The text is empty.") }
            return AutomationResponse(notes: [Self.info(createNote(text: text, makeKey: false))])
        case .read:
            guard let note = note(for: request) else { return Self.noteNotFound }
            return AutomationResponse(notes: [Self.info(note)], text: note.text)
        case .append:
            guard let note = note(for: request) else { return Self.noteNotFound }
            guard let text = request.text, !text.isBlank else { return .failure("The text is empty.") }
            // Appended text starts on its own line.
            let separator = note.text.isEmpty || note.text.last?.isNewline == true ? "" : "\n"
            if let controller = controllers[note.id] {
                guard controller.append(separator + text) else { return Self.noteBusy }
            } else {
                note.text += separator + text
                store.textDidChange(note)
            }
            return AutomationResponse(notes: [Self.info(note)])
        case .edit:
            guard let note = note(for: request) else { return Self.noteNotFound }
            return edit(note, request)
        }
    }

    /// Replaces one passage, and only if the note is still as the agent read it.
    private func edit(_ note: Note, _ request: AutomationRequest) -> AutomationResponse {
        guard request.revision == AutomationCoding.revision(of: note.text) else {
            return .failure("The note has changed since it was read. Nothing was changed; read it again first.")
        }
        guard let old = request.oldText, !old.isEmpty, let new = request.text, old != new else {
            return .failure("The old text must not be empty, and the new text must be different.")
        }
        let text = note.text as NSString
        let range = text.range(of: old, options: .literal)
        guard range.location != NSNotFound else {
            return .failure("The old text is not in the note. It must match exactly, including spaces and line breaks.")
        }
        let rest = NSRange(location: range.location + 1, length: text.length - range.location - 1)
        guard text.range(of: old, options: .literal, range: rest).location == NSNotFound else {
            return .failure("The old text occurs more than once. Include more of the text around it.")
        }
        let result = text.replacingCharacters(in: range, with: new)
        guard !result.isBlank else { return .failure("This would leave the note empty. Nothing was changed.") }
        if let controller = controllers[note.id] {
            guard controller.replaceText(in: range, with: new) else { return Self.noteBusy }
        } else {
            note.text = result
            store.textDidChange(note)
        }
        return AutomationResponse(notes: [Self.info(note)])
    }

    /// Notes that contain every word of the query, ignoring case and accents.
    private func search(_ query: String) -> AutomationResponse {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return .failure("The query is empty.") }
        let found = store.notes.compactMap { note -> AutomationResponse.NoteInfo? in
            guard words.allSatisfy({ note.text.localizedStandardContains($0) }) else { return nil }
            var info = Self.info(note)
            info.matches = note.text.split(whereSeparator: \.isNewline)
                .filter { line in words.contains { line.localizedStandardContains($0) } }
                .prefix(3)
                .map { $0.count > 200 ? $0.prefix(200) + "…" : String($0) }
            return info
        }
        return AutomationResponse(notes: found)
    }

    private static let noteNotFound = AutomationResponse.failure("No note has this id. List the notes to get valid ids.")

    private static let noteBusy = AutomationResponse.failure("The user is typing in this note. Nothing was changed; try again shortly.")

    private func note(for request: AutomationRequest) -> Note? {
        store.notes.first { $0.id == request.id }
    }

    private static func info(_ note: Note) -> AutomationResponse.NoteInfo {
        .init(id: note.id, title: note.title, isOpen: note.state.isOpen,
              createdAt: note.state.createdAt, modifiedAt: note.state.modifiedAt,
              revision: AutomationCoding.revision(of: note.text))
    }
}

extension AppDelegate: NSMenuDelegate {
    /// Fills File ▸ Reopen Closed Note each time it opens.
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === closedNotesMenu else { return }
        menu.removeAllItems()
        let closed = store.notes.filter { !$0.state.isOpen }
        if closed.isEmpty {
            let item = NSMenuItem(title: String(localized: "No Closed Notes"), action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
            return
        }
        for note in closed {
            let item = NSMenuItem(title: note.title, action: #selector(reopenNote(_:)), keyEquivalent: "")
            item.representedObject = note.id
            item.image = note.state.color.swatch
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Reopen All"), action: #selector(reopenAllNotes(_:)), keyEquivalent: "")
    }
}
