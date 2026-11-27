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
        if controllers.isEmpty {
            newNote(nil)
        }
        NSApp.activate()
    }

    func applicationWillTerminate(_ notification: Notification) {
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
    private func createNote(text: String) -> Note {
        let color = Preferences.shared.defaultColor ?? keyNoteController?.note.state.color ?? .yellow
        let note = store.createNote(frame: nextNoteFrame(), color: color, text: text)
        open(note, makeKey: true)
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

    /// A new note goes to the first free spot on the screen (from the top-left, row by row),
    /// so it doesn't cover other notes. When the screen is full, it cascades from the current note.
    private func nextNoteFrame() -> CGRect {
        let size = Preferences.shared.noteSize.size
        let screen = keyNoteController?.window?.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let gap: CGFloat = 12
        let occupied = controllers.values.compactMap { $0.window?.isVisible == true ? $0.window?.frame : nil }
            .map { $0.insetBy(dx: -gap, dy: -gap) }

        let margin: CGFloat = 24
        let step: CGFloat = 20
        var y = visible.maxY - margin - size.height
        while y >= visible.minY + margin {
            var x = visible.minX + margin
            while x + size.width <= visible.maxX - margin {
                let candidate = CGRect(origin: CGPoint(x: x, y: y), size: size)
                if let blocker = occupied.first(where: { $0.intersects(candidate) }) {
                    x = max(x + step, blocker.maxX)
                } else {
                    return candidate
                }
            }
            y -= step
        }

        // No free spot: cascade from the current note by a clearly visible offset.
        let offset: CGFloat = 40
        if let current = keyNoteController?.window?.frame {
            let frame = CGRect(x: current.minX + offset, y: current.maxY - offset - size.height,
                               width: size.width, height: size.height)
            if visible.contains(frame) { return frame }
        }
        let n = CGFloat(controllers.count % 8)
        return CGRect(x: visible.minX + margin + n * offset, y: visible.maxY - margin - size.height - n * offset,
                      width: size.width, height: size.height)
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
