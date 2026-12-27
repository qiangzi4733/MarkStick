import AppKit

/// User settings, stored in `UserDefaults`. Posts `didChangeNotification` when anything changes.
@MainActor
final class Preferences {
    static let shared = Preferences()
    static let didChangeNotification = Notification.Name("MarkStickPreferencesDidChange")

    enum FontStyle: String, CaseIterable {
        case system, serif, rounded, monospaced

        var displayName: String {
            switch self {
            case .system: String(localized: "System")
            case .serif: String(localized: "Serif")
            case .rounded: String(localized: "Rounded")
            case .monospaced: String(localized: "Monospaced")
            }
        }

        var design: NSFontDescriptor.SystemDesign {
            switch self {
            case .system: .default
            case .serif: .serif
            case .rounded: .rounded
            case .monospaced: .monospaced
            }
        }
    }

    enum NoteSize: String, CaseIterable {
        case small, medium, large, extraLarge

        var displayName: String {
            switch self {
            case .small: String(localized: "Small")
            case .medium: String(localized: "Medium")
            case .large: String(localized: "Large")
            case .extraLarge: String(localized: "Extra Large")
            }
        }

        var size: CGSize {
            switch self {
            case .small: CGSize(width: 240, height: 180)
            case .medium: CGSize(width: 300, height: 220)
            case .large: CGSize(width: 380, height: 300)
            case .extraLarge: CGSize(width: 480, height: 380)
            }
        }
    }

    /// The screen corner new notes are placed from, filling free spots row by row.
    enum NotePlacement: String, CaseIterable {
        case topLeft, topRight, bottomLeft, bottomRight

        var displayName: String {
            switch self {
            case .topLeft: String(localized: "Top Left")
            case .topRight: String(localized: "Top Right")
            case .bottomLeft: String(localized: "Bottom Left")
            case .bottomRight: String(localized: "Bottom Right")
            }
        }

        var startsAtTop: Bool { self == .topLeft || self == .topRight }
        var startsAtLeft: Bool { self == .topLeft || self == .bottomLeft }
    }

    /// Whether new notes fill a column before starting the next one (like Stickies) or a row.
    enum NoteFlow: String, CaseIterable {
        case columns, rows

        var displayName: String {
            switch self {
            case .columns: String(localized: "In Columns (Like Stickies)")
            case .rows: String(localized: "In Rows")
            }
        }
    }

    static let fontSizes: [CGFloat] = [11, 12, 13, 14, 15, 16, 18, 20, 24]

    private let defaults = UserDefaults.standard

    private enum Key {
        static let fontStyle = "fontStyle"
        static let fontSize = "fontSize"
        static let defaultColor = "defaultColor"
        static let noteSize = "noteSize"
        static let notePlacement = "notePlacement"
        static let noteFlow = "noteFlow"
        static let asksBeforeClosing = "asksBeforeClosing"
        static let hidesMarkup = "hidesMarkup"
    }

    private init() {
        defaults.register(defaults: [
            Key.fontStyle: FontStyle.system.rawValue,
            Key.fontSize: 14.0,
            Key.defaultColor: "",
            Key.noteSize: NoteSize.medium.rawValue,
            Key.notePlacement: NotePlacement.topLeft.rawValue,
            Key.noteFlow: NoteFlow.columns.rawValue,
            Key.asksBeforeClosing: true,
            Key.hidesMarkup: true,
        ])
    }

    private func changed() {
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }

    var fontStyle: FontStyle {
        get { FontStyle(rawValue: defaults.string(forKey: Key.fontStyle) ?? "") ?? .system }
        set { defaults.set(newValue.rawValue, forKey: Key.fontStyle); changed() }
    }

    var fontSize: CGFloat {
        get { min(max(CGFloat(defaults.double(forKey: Key.fontSize)), 10), 30) }
        set { defaults.set(Double(newValue), forKey: Key.fontSize); changed() }
    }

    /// Color for new notes; `nil` means "same as the current note".
    var defaultColor: NoteColor? {
        get { NoteColor(rawValue: defaults.string(forKey: Key.defaultColor) ?? "") }
        set { defaults.set(newValue?.rawValue ?? "", forKey: Key.defaultColor); changed() }
    }

    var noteSize: NoteSize {
        get { NoteSize(rawValue: defaults.string(forKey: Key.noteSize) ?? "") ?? .medium }
        set { defaults.set(newValue.rawValue, forKey: Key.noteSize); changed() }
    }

    var notePlacement: NotePlacement {
        get { NotePlacement(rawValue: defaults.string(forKey: Key.notePlacement) ?? "") ?? .topLeft }
        set { defaults.set(newValue.rawValue, forKey: Key.notePlacement); changed() }
    }

    var noteFlow: NoteFlow {
        get { NoteFlow(rawValue: defaults.string(forKey: Key.noteFlow) ?? "") ?? .columns }
        set { defaults.set(newValue.rawValue, forKey: Key.noteFlow); changed() }
    }

    /// Whether closing a note with content asks Close / Delete / Cancel.
    var asksBeforeClosing: Bool {
        get { defaults.bool(forKey: Key.asksBeforeClosing) }
        set { defaults.set(newValue, forKey: Key.asksBeforeClosing); changed() }
    }

    /// Hide Markdown markers outside the line being edited (live preview).
    var hidesMarkup: Bool {
        get { defaults.bool(forKey: Key.hidesMarkup) }
        set { defaults.set(newValue, forKey: Key.hidesMarkup); changed() }
    }

    /// What the `markstick` tool (and AI agents through it) may do. Off unless the user allows it.
    var automationAccess: AutomationAccess {
        get { AutomationAccess(rawValue: defaults.string(forKey: AutomationAccess.defaultsKey) ?? "") ?? .off }
        set { defaults.set(newValue.rawValue, forKey: AutomationAccess.defaultsKey); changed() }
    }

    /// The editor font in the chosen style.
    func font(ofSize size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        guard fontStyle != .system,
              let descriptor = base.fontDescriptor.withDesign(fontStyle.design),
              let font = NSFont(descriptor: descriptor, size: size) else { return base }
        return font
    }
}
