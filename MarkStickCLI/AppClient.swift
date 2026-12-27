import AppKit
import Foundation

/// Sends requests to the app, opening it in the background if needed.
enum AppClient {
    /// Matches the app's `-MarkStickDataFolder`, for testing without touching real notes.
    private static var testFolder: String? {
        #if DEBUG
        ProcessInfo.processInfo.environment["MARKSTICK_DATA_FOLDER"]
        #else
        nil
        #endif
    }

    private static var socketPath: String {
        if let testFolder {
            return URL(fileURLWithPath: testFolder, isDirectory: true)
                .appendingPathComponent(AutomationCoding.socketName).path
        }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MarkStick", isDirectory: true)
            .appendingPathComponent(AutomationCoding.socketName).path
    }

    static func send(_ request: AutomationRequest) throws -> AutomationResponse {
        let connection = try connect()
        defer { close(connection) }
        LocalSocket.setTimeout(15, on: connection)

        let response: AutomationResponse
        do {
            try LocalSocket.writeLine(AutomationCoding.encode(request), to: connection)
            response = try AutomationCoding.decode(AutomationResponse.self, from: LocalSocket.readLine(from: connection))
        } catch {
            throw LocalSocketError("MarkStick did not answer, so the request may or may not have been carried out. "
                                   + "Check the notes before trying again. (\(error.localizedDescription))")
        }
        if let error = response.error { throw LocalSocketError(error) }
        return response
    }

    private static func connect() throws -> Int32 {
        if let connection = try? LocalSocket.connect(to: socketPath) { return connection }
        guard isAllowed else {
            throw LocalSocketError("AI agent access is off. The user can turn it on in MarkStick ▸ Settings ▸ AI agents.")
        }
        if !isAppRunning { try openApp() }
        // Also covers an app that is still starting.
        let deadline = Date(timeIntervalSinceNow: 10)
        while Date() < deadline {
            usleep(100_000)
            if let connection = try? LocalSocket.connect(to: socketPath) { return connection }
        }
        throw LocalSocketError("Cannot reach MarkStick. Ask the user to quit and reopen it.")
    }

    /// Checked first, so the app is never opened just to refuse the request.
    private static var isAllowed: Bool {
        if testFolder != nil { return true }
        let appID = AutomationAccess.appIdentifier as CFString
        // The MCP server runs for a long time; read the current value, not a cached one.
        CFPreferencesAppSynchronize(appID)
        let value = CFPreferencesCopyAppValue(AutomationAccess.defaultsKey as CFString, appID) as? String
        return AutomationAccess(rawValue: value ?? "") ?? .off != .off
    }

    private static var isAppRunning: Bool {
        testFolder == nil
            && !NSRunningApplication.runningApplications(withBundleIdentifier: AutomationAccess.appIdentifier).isEmpty
    }

    /// Opens the app that contains this tool, without bringing it to the front.
    private static func openApp() throws {
        let tool = (Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])).resolvingSymlinksInPath()
        let app = tool.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard app.pathExtension == "app" else {
            throw LocalSocketError("MarkStick is not running, and this tool is not inside MarkStick.app, so it cannot open it.")
        }
        let open = Process()
        open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        open.arguments = ["-g", app.path, "--args", "-\(AutomationAccess.backgroundLaunchKey)", "YES"]
        if let testFolder {
            open.arguments = ["-n"] + open.arguments!
                + ["-MarkStickDataFolder", testFolder, "-\(AutomationAccess.defaultsKey)", "readWrite"]
        }
        // Stdin and stdout belong to the MCP connection.
        open.standardInput = FileHandle.nullDevice
        open.standardOutput = FileHandle.nullDevice
        try open.run()
        open.waitUntilExit()
        guard open.terminationStatus == 0 else { throw LocalSocketError("Cannot open MarkStick.") }
    }
}
