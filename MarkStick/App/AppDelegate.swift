import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = NoteStore()
    private var controllers: [String: NoteWindowController] = [:]
    private var closedNotesMenu: NSMenu?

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
        return menu
    }

    // MARK: Notes

    @objc func newNote(_ sender: Any?) {
        let note = store.createNote(frame: nextNoteFrame(), color: keyNoteController?.note.state.color ?? .yellow)
        open(note, makeKey: true)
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

    /// New notes cascade from the current note, like Stickies.
    private func nextNoteFrame() -> CGRect {
        guard let current = keyNoteController?.window?.frame else {
            return NoteStore.defaultFrame(offset: controllers.count)
        }
        var frame = CGRect(x: current.minX + 24, y: current.maxY - 24 - 220, width: 300, height: 220)
        if let visible = NSScreen.main?.visibleFrame, !visible.contains(frame) {
            frame = NoteStore.defaultFrame()
        }
        return frame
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
