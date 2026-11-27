import AppKit

@MainActor
protocol NotesOverviewDelegate: AnyObject {
    func overviewDidRequestShow(_ note: Note)
    func overviewDidRequestDelete(_ note: Note)
    func overviewDidRequestExport(_ note: Note)
}

/// The All Notes window: every note, open or closed, with search. Double-click or Return shows one.
final class NotesOverviewController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate,
                                     NSSearchFieldDelegate, NSMenuItemValidation {
    weak var delegate: NotesOverviewDelegate?
    private let store: NoteStore
    private let searchField = NSSearchField()
    private let tableView = OverviewTableView()
    private let countLabel = NSTextField(labelWithString: "")
    private var rows: [Note] = []

    init(store: NoteStore) {
        self.store = store
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 520),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = String(localized: "All Notes")
        window.minSize = NSSize(width: 300, height: 260)
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("AllNotes")
        super.init(window: window)
        if window.frame.origin == .zero { window.center() }
        buildContent(in: window)
        NotificationCenter.default.addObserver(self, selector: #selector(storeDidChange(_:)),
                                               name: NoteStore.didChangeNotification, object: store)
        reload()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func buildContent(in window: NSWindow) {
        let content = NSView()
        window.contentView = content

        searchField.placeholderString = String(localized: "Search Notes")
        searchField.delegate = self
        searchField.sendsSearchStringImmediately = true
        searchField.target = self
        searchField.action = #selector(searchChanged(_:))

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("note"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.rowHeight = 54
        tableView.style = .inset
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(showSelected(_:))
        tableView.onReturn = { [weak self] in self?.showSelected(nil) }
        tableView.onDelete = { [weak self] in self?.deleteSelected(nil) }
        tableView.menu = rowMenu()

        let scroll = NSScrollView()
        scroll.documentView = tableView
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false

        countLabel.font = .systemFont(ofSize: 11)
        countLabel.textColor = .secondaryLabelColor

        for view in [searchField, scroll, countLabel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            searchField.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
            searchField.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            searchField.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            scroll.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            countLabel.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: 6),
            countLabel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            countLabel.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -8),
        ])
    }

    private func rowMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: String(localized: "Show Note"), action: #selector(showSelected(_:)), keyEquivalent: "")
        menu.addItem(withTitle: String(localized: "Export…"), action: #selector(exportSelected(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Delete Note…"), action: #selector(deleteSelected(_:)), keyEquivalent: "")
        menu.items.forEach { $0.target = self }
        return menu
    }

    /// File ▸ Close (⌘W) closes this window too.
    @objc func closeNote(_ sender: Any?) {
        window?.performClose(sender)
    }

    func showWindowAndFocusSearch() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(searchField)
    }

    // MARK: Data

    @objc private func storeDidChange(_ notification: Notification) {
        // Typing in a note posts often; only refresh what's on screen.
        guard window?.isVisible == true else { return }
        reload()
    }

    @objc private func searchChanged(_ sender: Any?) { reload() }
    func controlTextDidChange(_ obj: Notification) { reload() }

    private func reload() {
        let selected = selectedNote
        let query = searchField.stringValue.trimmingCharacters(in: .whitespaces)
        rows = store.notes
            .filter { !$0.isEmpty || $0.state.isOpen }
            .filter { query.isEmpty || $0.text.localizedStandardContains(query) }
            .sorted { $0.state.modifiedAt > $1.state.modifiedAt }
        tableView.reloadData()
        if let selected, let row = rows.firstIndex(where: { $0 === selected }) {
            tableView.selectRowIndexes([row], byExtendingSelection: false)
        }
        let total = store.notes.count
        countLabel.stringValue = query.isEmpty
            ? String(localized: "\(total) notes")
            : String(localized: "\(rows.count) of \(total) notes")
    }

    private var selectedNote: Note? {
        let row = tableView.clickedRow >= 0 ? tableView.clickedRow : tableView.selectedRow
        return rows.indices.contains(row) ? rows[row] : nil
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = tableView.makeView(withIdentifier: OverviewCell.identifier, owner: self) as? OverviewCell ?? OverviewCell()
        cell.configure(with: rows[row])
        return cell
    }

    // MARK: Actions

    @objc private func showSelected(_ sender: Any?) {
        guard let note = selectedNote else { return }
        delegate?.overviewDidRequestShow(note)
    }

    @objc private func exportSelected(_ sender: Any?) {
        guard let note = selectedNote else { return }
        delegate?.overviewDidRequestExport(note)
    }

    @objc private func deleteSelected(_ sender: Any?) {
        guard let note = selectedNote else { return }
        delegate?.overviewDidRequestDelete(note)
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool { selectedNote != nil }

    /// Up / Down arrows in the search field move through the list.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.moveUp(_:)):
            guard !rows.isEmpty else { return true }
            let step = selector == #selector(NSResponder.moveDown(_:)) ? 1 : -1
            let row = min(max(tableView.selectedRow + step, 0), rows.count - 1)
            tableView.selectRowIndexes([row], byExtendingSelection: false)
            tableView.scrollRowToVisible(row)
            return true
        case #selector(NSResponder.insertNewline(_:)):
            if tableView.selectedRow < 0, !rows.isEmpty { tableView.selectRowIndexes([0], byExtendingSelection: false) }
            showSelected(nil)
            return true
        default:
            return false
        }
    }
}

/// Table view with Return to show and Delete to delete.
private final class OverviewTableView: NSTableView {
    var onReturn: (() -> Void)?
    var onDelete: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76: onReturn?()          // Return, Enter
        case 51, 117: onDelete?()         // Delete, Forward Delete
        default: super.keyDown(with: event)
        }
    }
}

/// One note in the list: color, title, the first lines, and when it changed.
private final class OverviewCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("OverviewCell")

    private let swatch = NSView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let snippetLabel = NSTextField(labelWithString: "")
    private let detailLabel = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        identifier = Self.identifier
        swatch.wantsLayer = true
        swatch.layer?.cornerRadius = 4
        swatch.layer?.borderWidth = 1
        swatch.layer?.borderColor = NSColor.black.withAlphaComponent(0.12).cgColor

        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingTail
        snippetLabel.font = .systemFont(ofSize: 11)
        snippetLabel.textColor = .secondaryLabelColor
        snippetLabel.lineBreakMode = .byTruncatingTail
        detailLabel.font = .systemFont(ofSize: 11)
        detailLabel.textColor = .tertiaryLabelColor
        detailLabel.alignment = .right
        detailLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        snippetLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        for view in [swatch, titleLabel, snippetLabel, detailLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            swatch.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            swatch.topAnchor.constraint(equalTo: topAnchor, constant: 9),
            swatch.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -9),
            swatch.widthAnchor.constraint(equalToConstant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: swatch.trailingAnchor, constant: 10),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: detailLabel.leadingAnchor, constant: -8),
            detailLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            detailLabel.firstBaselineAnchor.constraint(equalTo: titleLabel.firstBaselineAnchor),
            snippetLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            snippetLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            snippetLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(with note: Note) {
        swatch.layer?.backgroundColor = note.state.color.ink.cgColor
        titleLabel.stringValue = note.title
        // Each line is converted on its own, so list markers at line starts become • and ☐.
        let lines = note.text.split(whereSeparator: \.isNewline)
            .map { PlainText.from(markdown: String($0)).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        snippetLabel.stringValue = lines.dropFirst().prefix(3).joined(separator: "  ·  ")
        let date = note.state.modifiedAt.formatted(.relative(presentation: .named))
        detailLabel.stringValue = note.state.isOpen ? date : String(localized: "Closed") + " · " + date
    }
}
