import AppKit

/// Builds the menu bar in code. Shortcuts follow macOS Stickies where it has one
/// (⌘M collapse, ⌘1–⌘6 colors, ⌥⌘F float, ⌥⌘T translucent).
@MainActor
enum MainMenu {
    struct Menus {
        let main: NSMenu
        let window: NSMenu
        let closedNotes: NSMenu
    }

    static func build() -> Menus {
        let main = NSMenu()
        let closedNotes = NSMenu(title: "Reopen Closed Note")
        let window = windowMenu()

        main.addItem(submenu: appMenu())
        main.addItem(submenu: fileMenu(closedNotes: closedNotes))
        main.addItem(submenu: editMenu())
        main.addItem(submenu: colorMenu())
        main.addItem(submenu: window)
        main.addItem(submenu: NSMenu(title: "Help"))
        return Menus(main: main, window: window, closedNotes: closedNotes)
    }

    private static func appMenu() -> NSMenu {
        let name = ProcessInfo.processInfo.processName
        let menu = NSMenu(title: name)
        menu.addItem(withTitle: "About \(name)", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                     keyEquivalent: "")
        menu.addItem(.separator())
        let services = NSMenu(title: "Services")
        menu.addItem(submenu: services)
        NSApp.servicesMenu = services
        menu.addItem(.separator())
        menu.addItem(withTitle: "Hide \(name)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        menu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)),
                     keyEquivalent: "h", modifiers: [.command, .option])
        menu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit \(name)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return menu
    }

    private static func fileMenu(closedNotes: NSMenu) -> NSMenu {
        let menu = NSMenu(title: "File")
        menu.addItem(withTitle: "New Note", action: #selector(AppDelegate.newNote(_:)), keyEquivalent: "n")
        menu.addItem(withTitle: "Close Note", action: #selector(NoteWindowController.closeNote(_:)), keyEquivalent: "w")
        let reopen = NSMenuItem(title: closedNotes.title, action: nil, keyEquivalent: "")
        reopen.submenu = closedNotes
        menu.addItem(reopen)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Delete Note…", action: #selector(NoteWindowController.deleteNote(_:)), keyEquivalent: "")
        return menu
    }

    private static func editMenu() -> NSMenu {
        let menu = NSMenu(title: "Edit")
        menu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        menu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z", modifiers: [.command, .shift])
        menu.addItem(.separator())
        menu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        menu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        menu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        menu.addItem(withTitle: "Paste and Match Style", action: #selector(NSTextView.pasteAsPlainText(_:)),
                     keyEquivalent: "v", modifiers: [.command, .option, .shift])
        menu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        menu.addItem(.separator())

        let find = NSMenu(title: "Find")
        let findActions: [(String, NSTextFinder.Action, String, NSEvent.ModifierFlags)] = [
            ("Find…", .showFindInterface, "f", [.command]),
            ("Find and Replace…", .showReplaceInterface, "f", [.command, .option]),
            ("Find Next", .nextMatch, "g", [.command]),
            ("Find Previous", .previousMatch, "g", [.command, .shift]),
            ("Use Selection for Find", .setSearchString, "e", [.command]),
        ]
        for (title, action, key, modifiers) in findActions {
            let item = find.addItem(withTitle: title, action: #selector(NSResponder.performTextFinderAction(_:)),
                                    keyEquivalent: key, modifiers: modifiers)
            item.tag = action.rawValue
        }
        menu.addItem(submenu: find)
        return menu
    }

    private static func colorMenu() -> NSMenu {
        let menu = NSMenu(title: "Color")
        for (index, color) in NoteColor.allCases.enumerated() {
            let item = menu.addItem(withTitle: color.displayName,
                                    action: #selector(NoteWindowController.setNoteColor(_:)),
                                    keyEquivalent: "\(index + 1)")
            item.tag = index
            item.image = color.swatch
        }
        return menu
    }

    private static func windowMenu() -> NSMenu {
        let menu = NSMenu(title: "Window")
        menu.addItem(withTitle: "Collapse", action: #selector(NoteWindowController.toggleCollapsed(_:)), keyEquivalent: "m")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Float on Top", action: #selector(NoteWindowController.toggleFloating(_:)),
                     keyEquivalent: "f", modifiers: [.command, .option])
        menu.addItem(withTitle: "Translucent", action: #selector(NoteWindowController.toggleTranslucent(_:)),
                     keyEquivalent: "t", modifiers: [.command, .option])
        menu.addItem(.separator())
        menu.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        return menu
    }
}

private extension NSMenu {
    @discardableResult
    func addItem(withTitle title: String, action: Selector?, keyEquivalent: String,
                 modifiers: NSEvent.ModifierFlags) -> NSMenuItem {
        let item = addItem(withTitle: title, action: action, keyEquivalent: keyEquivalent)
        item.keyEquivalentModifierMask = modifiers
        return item
    }

    func addItem(submenu: NSMenu) {
        let item = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        addItem(item)
    }
}
