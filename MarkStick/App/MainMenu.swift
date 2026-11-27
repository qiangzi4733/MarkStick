import AppKit

/// Builds the menu bar in code. Shortcuts follow macOS Stickies where it has one
/// (⌘M collapse, ⌘1–⌘6 colors, ⌥⌘F float, ⌥⌘T translucent).
@MainActor
enum MainMenu {
    struct Menus {
        let main: NSMenu
        let window: NSMenu
        let help: NSMenu
        let closedNotes: NSMenu
    }

    static func build() -> Menus {
        let main = NSMenu()
        let closedNotes = NSMenu(title: String(localized: "Reopen Closed Note"))
        let window = windowMenu()
        let help = NSMenu(title: String(localized: "Help"))

        main.addItem(submenu: appMenu())
        main.addItem(submenu: fileMenu(closedNotes: closedNotes))
        main.addItem(submenu: editMenu())
        main.addItem(submenu: colorMenu())
        main.addItem(submenu: window)
        main.addItem(submenu: help)
        return Menus(main: main, window: window, help: help, closedNotes: closedNotes)
    }

    /// One item per note color, with swatches and (optionally) ⌘1–⌘6. Target is the responder chain.
    static func colorItems(withShortcuts: Bool = true) -> [NSMenuItem] {
        NoteColor.allCases.enumerated().map { index, color in
            let item = NSMenuItem(title: color.displayName,
                                  action: #selector(NoteWindowController.setNoteColor(_:)),
                                  keyEquivalent: withShortcuts ? "\(index + 1)" : "")
            item.tag = index
            item.image = color.swatch
            return item
        }
    }

    private static func appMenu() -> NSMenu {
        let name = ProcessInfo.processInfo.processName
        let menu = NSMenu(title: name)
        menu.addItem(withTitle: String(localized: "About \(name)"),
                     action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Settings…"), action: #selector(AppDelegate.showPreferences(_:)),
                     keyEquivalent: ",")
        menu.addItem(.separator())
        let services = NSMenu(title: String(localized: "Services"))
        menu.addItem(submenu: services)
        NSApp.servicesMenu = services
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Hide \(name)"), action: #selector(NSApplication.hide(_:)),
                     keyEquivalent: "h")
        menu.addItem(withTitle: String(localized: "Hide Others"),
                     action: #selector(NSApplication.hideOtherApplications(_:)),
                     keyEquivalent: "h", modifiers: [.command, .option])
        menu.addItem(withTitle: String(localized: "Show All"),
                     action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Quit \(name)"), action: #selector(NSApplication.terminate(_:)),
                     keyEquivalent: "q")
        return menu
    }

    private static func fileMenu(closedNotes: NSMenu) -> NSMenu {
        let menu = NSMenu(title: String(localized: "File"))
        menu.addItem(withTitle: String(localized: "New Note"), action: #selector(AppDelegate.newNote(_:)),
                     keyEquivalent: "n")
        menu.addItem(withTitle: String(localized: "Close Note"), action: #selector(NoteWindowController.closeNote(_:)),
                     keyEquivalent: "w")
        let reopen = NSMenuItem(title: closedNotes.title, action: nil, keyEquivalent: "")
        reopen.submenu = closedNotes
        menu.addItem(reopen)
        menu.addItem(withTitle: String(localized: "All Notes"), action: #selector(AppDelegate.showAllNotes(_:)),
                     keyEquivalent: "l", modifiers: [.command, .shift])
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Import…"), action: #selector(AppDelegate.importNotes(_:)),
                     keyEquivalent: "")
        menu.addItem(withTitle: String(localized: "Export…"), action: #selector(NoteWindowController.exportNote(_:)),
                     keyEquivalent: "e", modifiers: [.command, .shift])
        menu.addItem(withTitle: String(localized: "Export All Notes…"), action: #selector(AppDelegate.exportAllNotes(_:)),
                     keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Print…"), action: #selector(NoteWindowController.printNote(_:)),
                     keyEquivalent: "p")
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Delete Note…"),
                     action: #selector(NoteWindowController.deleteNote(_:)), keyEquivalent: "")
        return menu
    }

    private static func editMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "Edit"))
        menu.addItem(withTitle: String(localized: "Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        menu.addItem(withTitle: String(localized: "Redo"), action: Selector(("redo:")), keyEquivalent: "z",
                     modifiers: [.command, .shift])
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        menu.addItem(withTitle: String(localized: "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        menu.addItem(withTitle: String(localized: "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        menu.addItem(withTitle: String(localized: "Paste and Match Style"),
                     action: #selector(NSTextView.pasteAsPlainText(_:)),
                     keyEquivalent: "v", modifiers: [.command, .option, .shift])
        menu.addItem(withTitle: String(localized: "Select All"), action: #selector(NSText.selectAll(_:)),
                     keyEquivalent: "a")
        menu.addItem(.separator())

        let find = NSMenu(title: String(localized: "Find"))
        let findActions: [(String, NSTextFinder.Action, String, NSEvent.ModifierFlags)] = [
            (String(localized: "Find…"), .showFindInterface, "f", [.command]),
            (String(localized: "Find and Replace…"), .showReplaceInterface, "f", [.command, .option]),
            (String(localized: "Find Next"), .nextMatch, "g", [.command]),
            (String(localized: "Find Previous"), .previousMatch, "g", [.command, .shift]),
            (String(localized: "Use Selection for Find"), .setSearchString, "e", [.command]),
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
        let menu = NSMenu(title: String(localized: "Color"))
        colorItems().forEach(menu.addItem)
        return menu
    }

    private static func windowMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "Window"))
        menu.addItem(withTitle: String(localized: "Collapse"),
                     action: #selector(NoteWindowController.toggleCollapsed(_:)), keyEquivalent: "m")
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Float on Top"),
                     action: #selector(NoteWindowController.toggleFloating(_:)),
                     keyEquivalent: "f", modifiers: [.command, .option])
        menu.addItem(withTitle: String(localized: "Translucent"),
                     action: #selector(NoteWindowController.toggleTranslucent(_:)),
                     keyEquivalent: "t", modifiers: [.command, .option])
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Arrange Notes"), action: #selector(AppDelegate.arrangeNotes(_:)),
                     keyEquivalent: "")
        menu.addItem(withTitle: String(localized: "All Notes"), action: #selector(AppDelegate.showAllNotes(_:)),
                     keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Bring All to Front"),
                     action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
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
