import Darwin
import Foundation

struct LocalSocketError: LocalizedError {
    var errorDescription: String?

    init(_ message: String) { errorDescription = message }

    static func system(_ operation: String) -> LocalSocketError {
        LocalSocketError("\(operation): \(String(cString: strerror(errno)))")
    }
}

/// Small helpers over Unix domain sockets, shared by the app and the `markstick` tool.
enum LocalSocket {
    static func make() throws -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw LocalSocketError.system("socket") }
        configure(fd)
        return fd
    }

    /// A peer that went away must cause an error, not a SIGPIPE that ends the process.
    static func configure(_ fd: Int32) {
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
    }

    static func setTimeout(_ seconds: Int, on fd: Int32) {
        var timeout = timeval(tv_sec: seconds, tv_usec: 0)
        let size = socklen_t(MemoryLayout<timeval>.size)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, size)
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, size)
    }

    static func connect(to path: String) throws -> Int32 {
        let fd = try make()
        do {
            let result = try withAddress(path) { Darwin.connect(fd, $0, $1) }
            guard result == 0 else { throw LocalSocketError.system("connect") }
            return fd
        } catch {
            close(fd)
            throw error
        }
    }

    static func withAddress<R>(_ path: String, _ body: (UnsafePointer<sockaddr>, socklen_t) -> R) throws -> R {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else {
            throw LocalSocketError("Socket path is too long: \(path)")
        }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                body($0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
    }

    /// Reads up to a newline, which is not included in the result.
    static func readLine(from fd: Int32, limit: Int = .max) throws -> Data {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let count = read(fd, &buffer, buffer.count)
            if count < 0 {
                if errno == EINTR { continue }
                throw LocalSocketError.system("read")
            }
            guard count > 0 else { throw LocalSocketError("The connection closed early.") }
            if let end = buffer[..<count].firstIndex(of: 0x0A) {
                data.append(contentsOf: buffer[..<end])
                return data
            }
            data.append(contentsOf: buffer[..<count])
            guard data.count <= limit else { throw LocalSocketError("The message is too large.") }
        }
    }

    static func writeLine(_ line: Data, to fd: Int32) throws {
        try (line + [0x0A]).withUnsafeBytes { bytes in
            var offset = 0
            while offset < bytes.count {
                let count = write(fd, bytes.baseAddress! + offset, bytes.count - offset)
                if count < 0 {
                    if errno == EINTR { continue }
                    throw LocalSocketError.system("write")
                }
                offset += count
            }
        }
    }
}
