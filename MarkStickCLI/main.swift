import Foundation

let usage = """
    Usage:
      markstick list                  List notes: id, revision, date changed, title
      markstick search <words>        List the notes that contain every word
      markstick read <id>             Print a note's Markdown
      markstick create [text]         Create a note
      markstick append <id> [text]    Add text to the end of a note
      markstick edit <id> <revision> <old text> <new text>
                                      Replace text that occurs once in a note
      markstick mcp                   Run as an MCP server on stdin/stdout

    Without [text], the text is read from standard input.

    """

func fail(_ message: String, code: Int32 = 1) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(code)
}

func standardInput() -> String {
    String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
}

func printList(_ response: AutomationResponse) {
    for note in response.notes ?? [] {
        print(note.id, note.revision, note.modifiedAt.ISO8601Format(), note.title, separator: "\t")
    }
}

let arguments = Array(CommandLine.arguments.dropFirst())

do {
    switch (arguments.first, arguments.count) {
    case ("list", 1):
        printList(try AppClient.send(AutomationRequest(method: .list)))
    case ("search", 2...):
        let query = arguments.dropFirst().joined(separator: " ")
        printList(try AppClient.send(AutomationRequest(method: .search, query: query)))
    case ("read", 2):
        print(try AppClient.send(AutomationRequest(method: .read, id: arguments[1])).text ?? "")
    case ("create", 1...2):
        let text = arguments.count == 2 ? arguments[1] : standardInput()
        let response = try AppClient.send(AutomationRequest(method: .create, text: text))
        print(response.notes?.first?.id ?? "")
    case ("append", 2...3):
        let text = arguments.count == 3 ? arguments[2] : standardInput()
        _ = try AppClient.send(AutomationRequest(method: .append, id: arguments[1], text: text))
    case ("edit", 5):
        _ = try AppClient.send(AutomationRequest(method: .edit, id: arguments[1], text: arguments[4],
                                                 oldText: arguments[3], revision: arguments[2]))
    case ("mcp", 1):
        MCPServer.run()
    case ("help", _), ("--help", _), ("-h", _):
        print(usage, terminator: "")
    default:
        fail(usage, code: 64)
    }
} catch {
    fail(error.localizedDescription)
}
