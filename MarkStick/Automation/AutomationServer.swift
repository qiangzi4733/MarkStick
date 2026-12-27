import Darwin
import Foundation
import os

/// Listens on a Unix socket for the `markstick` tool. Only processes of the same user can
/// connect; sockets are handled in the background and requests on the main actor.
@MainActor
final class AutomationServer {
    typealias Handler = @MainActor @Sendable (AutomationRequest) -> AutomationResponse

    private nonisolated static let maximumRequestSize = 4 * 1024 * 1024
    private nonisolated static let logger = Logger(subsystem: "io.github.qiangzi4733.MarkStick", category: "Automation")

    private let path: String
    private let handler: Handler
    private var source: (any DispatchSourceRead)?

    init(socketURL: URL, handler: @escaping Handler) {
        path = socketURL.path
        self.handler = handler
    }

    func start() -> Bool {
        do {
            try removeStaleSocket()
            let listener = try LocalSocket.make()
            do {
                guard try LocalSocket.withAddress(path, { bind(listener, $0, $1) }) == 0 else {
                    throw LocalSocketError.system("bind")
                }
                guard chmod(path, 0o600) == 0 else { throw LocalSocketError.system("chmod") }
                guard listen(listener, 8) == 0 else { throw LocalSocketError.system("listen") }
                _ = fcntl(listener, F_SETFL, O_NONBLOCK)
            } catch {
                close(listener)
                throw error
            }
            source = Self.makeSource(listener: listener, handler: handler)
            return true
        } catch {
            Self.logger.error("Cannot start automation: \(error.localizedDescription)")
            return false
        }
    }

    func stop() {
        guard let source else { return }
        source.cancel()
        self.source = nil
        unlink(path)
    }

    /// Removes a socket left by a crash, but never one that another running copy answers on.
    private func removeStaleSocket() throws {
        var info = stat()
        guard lstat(path, &info) == 0 else { return }
        guard info.st_mode & S_IFMT == S_IFSOCK else {
            throw LocalSocketError("\(path) exists and is not a socket")
        }
        if let fd = try? LocalSocket.connect(to: path) {
            close(fd)
            throw LocalSocketError("another copy of MarkStick is already listening")
        }
        unlink(path)
    }

    // Nonisolated, so the closures below don't inherit the main actor: they run in the background.
    private nonisolated static func makeSource(listener: Int32, handler: @escaping Handler) -> any DispatchSourceRead {
        let source = DispatchSource.makeReadSource(fileDescriptor: listener, queue: .global(qos: .userInitiated))
        source.setEventHandler {
            let connection = accept(listener, nil, nil)
            guard connection >= 0 else { return }
            DispatchQueue.global(qos: .userInitiated).async {
                serve(connection, handler: handler)
            }
        }
        source.setCancelHandler { close(listener) }
        source.resume()
        return source
    }

    private nonisolated static func serve(_ connection: Int32, handler: @escaping Handler) {
        var user = uid_t()
        var group = gid_t()
        guard getpeereid(connection, &user, &group) == 0, user == getuid() else {
            close(connection)
            return
        }
        LocalSocket.configure(connection)
        // Accepted sockets inherit O_NONBLOCK from the listener.
        _ = fcntl(connection, F_SETFL, 0)
        LocalSocket.setTimeout(5, on: connection)

        let request: AutomationRequest
        do {
            let line = try LocalSocket.readLine(from: connection, limit: maximumRequestSize)
            request = try AutomationCoding.decode(AutomationRequest.self, from: line)
        } catch {
            reply(.failure("Invalid request: \(error.localizedDescription)"), to: connection)
            return
        }
        Task { @MainActor in
            let response = handler(request)
            DispatchQueue.global(qos: .userInitiated).async {
                reply(response, to: connection)
            }
        }
    }

    private nonisolated static func reply(_ response: AutomationResponse, to connection: Int32) {
        defer { close(connection) }
        do {
            try LocalSocket.writeLine(AutomationCoding.encode(response), to: connection)
        } catch {
            logger.error("Cannot reply: \(error.localizedDescription)")
        }
    }
}
