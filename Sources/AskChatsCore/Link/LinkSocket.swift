import Darwin
import Foundation

/// The private socket the app listens on. It lives in the app's own folder and only this user can connect.
public final class LinkServer: @unchecked Sendable {
    private let path: String
    private let onConnection: @Sendable (LinkChannel) -> Void
    private let state = NSLock()
    private var descriptor: Int32 = -1

    public init(path: String, onConnection: @escaping @Sendable (LinkChannel) -> Void) {
        self.path = path
        self.onConnection = onConnection
    }

    /// Throws `badPath` when another copy of the app is already listening.
    public func start() throws {
        if let other = try? LinkSocket.connect(to: path) {
            Darwin.close(other)
            throw LinkError.badPath
        }
        unlink(path)
        let descriptor = try LinkSocket.make()
        let bound = try LinkSocket.withAddress(path) { Darwin.bind(descriptor, $0, $1) }
        guard bound == 0, chmod(path, 0o600) == 0, listen(descriptor, 16) == 0 else {
            Darwin.close(descriptor)
            throw LinkError.badPath
        }
        state.withLock { self.descriptor = descriptor }
        let onConnection = onConnection
        let thread = Thread {
            while true {
                let client = accept(descriptor, nil, nil)
                if client < 0 {
                    if errno == EINTR || errno == ECONNABORTED { continue }
                    return
                }
                var user: uid_t = 0, group: gid_t = 0
                guard getpeereid(client, &user, &group) == 0, user == getuid() else {
                    Darwin.close(client)
                    continue
                }
                LinkSocket.quiet(client)
                onConnection(LinkChannel(input: client, output: client))
            }
        }
        thread.name = "AskChats link server"
        thread.start()
    }

    public func stop() {
        state.withLock {
            guard descriptor >= 0 else { return }
            Darwin.shutdown(descriptor, SHUT_RDWR)
            Darwin.close(descriptor)
            descriptor = -1
            unlink(path)
        }
    }
}

public enum LinkSocket {
    /// Throws `notRunning` when the app is not listening.
    public static func channel(to path: String) throws -> LinkChannel {
        let descriptor = try connect(to: path)
        return LinkChannel(input: descriptor, output: descriptor)
    }

    static func connect(to path: String) throws -> Int32 {
        let descriptor = try make()
        let connected = try withAddress(path) { Darwin.connect(descriptor, $0, $1) }
        guard connected == 0 else {
            Darwin.close(descriptor)
            throw LinkError.notRunning
        }
        return descriptor
    }

    static func make() throws -> Int32 {
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw LinkError.badPath }
        quiet(descriptor)
        return descriptor
    }

    /// Writing to a closed socket returns an error instead of ending the process.
    static func quiet(_ descriptor: Int32) {
        var on: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
    }

    static func withAddress(_ path: String, _ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) throws -> Int32 {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard !bytes.isEmpty, bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { throw LinkError.badPath }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }
}
