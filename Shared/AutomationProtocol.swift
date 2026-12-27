import CryptoKit
import Foundation

/// What AI agents may do through the `markstick` tool, chosen in the app's Settings.
enum AutomationAccess: String, CaseIterable, Sendable {
    case off, readOnly, readWrite

    static let appIdentifier = "io.github.qiangzi4733.MarkStick"
    static let defaultsKey = "automationAccess"
    /// Passed by the tool when it opens the app, so it stays in the background.
    static let backgroundLaunchKey = "openedByAutomation"
}

/// Messages between the `markstick` tool and the app: one JSON request and one JSON response
/// per connection, each on a single line.
struct AutomationRequest: Codable, Sendable {
    enum Method: String, Codable, Sendable {
        case list, search, read, create, append, edit

        var changesNotes: Bool {
            switch self {
            case .list, .search, .read: false
            case .create, .append, .edit: true
            }
        }
    }

    var method: Method
    /// The note to read or change.
    var id: String?
    /// Markdown for a new note, to append, or to put in place of `oldText`.
    var text: String?
    /// For `edit`: the text to replace, which must occur exactly once.
    var oldText: String?
    /// For `edit`: the note's revision when it was read.
    var revision: String?
    /// For `search`: words that must all occur in a note.
    var query: String?
}

struct AutomationResponse: Codable, Sendable {
    struct NoteInfo: Codable, Sendable {
        var id: String
        var title: String
        var isOpen: Bool
        var createdAt: Date
        var modifiedAt: Date
        /// Changes whenever the note's text does.
        var revision: String
        /// For `search`: the first lines that contain a search word.
        var matches: [String]?
    }

    /// Set only when the request failed.
    var error: String?
    /// All notes for `list`, otherwise the note that was read, created or changed.
    var notes: [NoteInfo]?
    /// The note's Markdown, for `read`.
    var text: String?

    static func failure(_ message: String) -> AutomationResponse {
        AutomationResponse(error: message)
    }
}

enum AutomationCoding {
    static let socketName = "automation.sock"

    static func revision(of text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(6).map { String(format: "%02x", $0) }.joined()
    }

    static func encode(_ value: some Encodable, pretty: Bool = false) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes] : []
        return try encoder.encode(value)
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: data)
    }
}
