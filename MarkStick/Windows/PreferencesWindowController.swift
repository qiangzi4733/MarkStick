import AppKit
import ServiceManagement

/// The Settings window: editor font, new-note color and size, and behavior.
final class PreferencesWindowController: NSWindowController {
    private let prefs = Preferences.shared
    private let fontPopUp = NSPopUpButton()
    private let sizePopUp = NSPopUpButton()
    private let colorPopUp = NSPopUpButton()
    private let notePopUp = NSPopUpButton()
    private let placementPopUp = NSPopUpButton()
    private let flowPopUp = NSPopUpButton()
    private let hideMarkupBox = NSButton(checkboxWithTitle: String(localized: "Hide Markdown syntax outside the line being edited"),
                                         target: nil, action: nil)
    private let askBox = NSButton(checkboxWithTitle: String(localized: "Ask before closing a note"),
                                  target: nil, action: nil)
    private let loginBox = NSButton(checkboxWithTitle: String(localized: "Open MarkStick at login"),
                                    target: nil, action: nil)

    private let agentPopUp = NSPopUpButton()

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 260),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = String(localized: "Settings")
        window.isReleasedWhenClosed = false
        super.init(window: window)
        build(in: window)
        load()
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func build(in window: NSWindow) {
        for style in Preferences.FontStyle.allCases { fontPopUp.addItem(withTitle: style.displayName) }
        for size in Preferences.fontSizes { sizePopUp.addItem(withTitle: String(localized: "\(Int(size)) pt")) }
        colorPopUp.addItem(withTitle: String(localized: "Same as Current Note"))
        colorPopUp.menu?.addItem(.separator())
        for color in NoteColor.allCases {
            colorPopUp.addItem(withTitle: color.displayName)
            colorPopUp.lastItem?.image = color.swatch
            colorPopUp.lastItem?.representedObject = color.rawValue
        }
        for size in Preferences.NoteSize.allCases {
            let s = size.size
            notePopUp.addItem(withTitle: String(localized: "\(size.displayName) (\(Int(s.width)) × \(Int(s.height)))"))
        }
        for placement in Preferences.NotePlacement.allCases { placementPopUp.addItem(withTitle: placement.displayName) }
        for flow in Preferences.NoteFlow.allCases { flowPopUp.addItem(withTitle: flow.displayName) }
        for access in AutomationAccess.allCases { agentPopUp.addItem(withTitle: access.displayName) }

        for control in [fontPopUp, sizePopUp, colorPopUp, notePopUp, placementPopUp, flowPopUp, hideMarkupBox, askBox, loginBox, agentPopUp] as [NSControl] {
            control.target = self
            control.action = #selector(changed(_:))
        }

        func label(_ text: String) -> NSTextField {
            let field = NSTextField(labelWithString: text)
            field.alignment = .right
            return field
        }
        let fontRow = NSStackView(views: [fontPopUp, sizePopUp])
        let placementRow = NSStackView(views: [placementPopUp, flowPopUp])
        let agentNote = NSTextField(wrappingLabelWithString: String(localized: "Lets AI agents on this Mac use your notes through MCP. Notes they read may be sent to their AI provider."))
        agentNote.font = .preferredFont(forTextStyle: .subheadline)
        agentNote.textColor = .secondaryLabelColor
        agentNote.preferredMaxLayoutWidth = 320
        let grid = NSGridView(views: [
            [label(String(localized: "Font:")), fontRow],
            [label(String(localized: "New note color:")), colorPopUp],
            [label(String(localized: "New note size:")), notePopUp],
            [label(String(localized: "Place new notes:")), placementRow],
            [label(String(localized: "Editing:")), hideMarkupBox],
            [NSGridCell.emptyContentView, askBox],
            [label(String(localized: "Startup:")), loginBox],
            [label(String(localized: "AI agents:")), agentPopUp],
            [NSGridCell.emptyContentView, agentNote],
        ])
        grid.rowSpacing = 10
        grid.columnSpacing = 8
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline
        grid.row(at: 4).topPadding = 8
        grid.row(at: 6).topPadding = 8
        grid.row(at: 7).topPadding = 8

        let content = NSView()
        grid.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            grid.trailingAnchor.constraint(lessThanOrEqualTo: content.trailingAnchor, constant: -20),
            grid.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
        ])
        window.contentView = content
        window.setContentSize(content.fittingSize)
    }

    private func load() {
        fontPopUp.selectItem(at: Preferences.FontStyle.allCases.firstIndex(of: prefs.fontStyle) ?? 0)
        sizePopUp.selectItem(at: Preferences.fontSizes.firstIndex(of: prefs.fontSize)
                             ?? Preferences.fontSizes.firstIndex(of: 14) ?? 0)
        if let color = prefs.defaultColor,
           let item = colorPopUp.itemArray.first(where: { $0.representedObject as? String == color.rawValue }) {
            colorPopUp.select(item)
        } else {
            colorPopUp.selectItem(at: 0)
        }
        notePopUp.selectItem(at: Preferences.NoteSize.allCases.firstIndex(of: prefs.noteSize) ?? 1)
        placementPopUp.selectItem(at: Preferences.NotePlacement.allCases.firstIndex(of: prefs.notePlacement) ?? 0)
        flowPopUp.selectItem(at: Preferences.NoteFlow.allCases.firstIndex(of: prefs.noteFlow) ?? 0)
        hideMarkupBox.state = prefs.hidesMarkup ? .on : .off
        askBox.state = prefs.asksBeforeClosing ? .on : .off
        agentPopUp.selectItem(at: AutomationAccess.allCases.firstIndex(of: prefs.automationAccess) ?? 0)
        loadLoginItem()
    }

    /// The login item lives in the system (System Settings ▸ General ▸ Login Items), not in
    /// `UserDefaults`, so the checkbox always reflects its current status.
    private func loadLoginItem() {
        loginBox.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    private func setLaunchesAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            if !enabled || service.status != .requiresApproval {
                let alert = NSAlert(error: error)
                alert.messageText = String(localized: "Couldn’t change the login item setting.")
                alert.informativeText = error.localizedDescription
                if let window { alert.beginSheetModal(for: window) }
            }
        }
        if enabled, service.status == .requiresApproval {
            let alert = NSAlert()
            alert.messageText = String(localized: "MarkStick needs your approval in System Settings ▸ General ▸ Login Items.")
            alert.addButton(withTitle: String(localized: "Open System Settings"))
            alert.addButton(withTitle: String(localized: "OK"))
            if let window {
                alert.beginSheetModal(for: window) { response in
                    if response == .alertFirstButtonReturn { SMAppService.openSystemSettingsLoginItems() }
                }
            }
        }
        loadLoginItem()
    }

    /// Settings apply right away, like other macOS settings windows.
    @objc private func changed(_ sender: NSControl) {
        switch sender {
        case fontPopUp: prefs.fontStyle = Preferences.FontStyle.allCases[fontPopUp.indexOfSelectedItem]
        case sizePopUp: prefs.fontSize = Preferences.fontSizes[sizePopUp.indexOfSelectedItem]
        case colorPopUp: prefs.defaultColor = NoteColor(rawValue: colorPopUp.selectedItem?.representedObject as? String ?? "")
        case notePopUp: prefs.noteSize = Preferences.NoteSize.allCases[notePopUp.indexOfSelectedItem]
        case placementPopUp: prefs.notePlacement = Preferences.NotePlacement.allCases[placementPopUp.indexOfSelectedItem]
        case flowPopUp: prefs.noteFlow = Preferences.NoteFlow.allCases[flowPopUp.indexOfSelectedItem]
        case hideMarkupBox: prefs.hidesMarkup = hideMarkupBox.state == .on
        case askBox: prefs.asksBeforeClosing = askBox.state == .on
        case loginBox: setLaunchesAtLogin(loginBox.state == .on)
        case agentPopUp: prefs.automationAccess = AutomationAccess.allCases[agentPopUp.indexOfSelectedItem]
        default: break
        }
    }

    /// File ▸ Close (⌘W) closes this window too.
    @objc func closeNote(_ sender: Any?) {
        window?.performClose(sender)
    }

    /// Shows the window with current values (the close prompt can change them meanwhile).
    func present() {
        load()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

private extension AutomationAccess {
    var displayName: String {
        switch self {
        case .off: String(localized: "Off")
        case .readOnly: String(localized: "Read Only")
        case .readWrite: String(localized: "Read and Write")
        }
    }
}
