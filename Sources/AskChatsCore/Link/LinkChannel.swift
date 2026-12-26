import Darwin
import Foundation

public enum LinkError: Error, Equatable, LocalizedError {
    case notRunning
    case closed
    case timedOut
    case tooLarge
    case badPath
    /// The other side answered with an error.
    case refused(String)

    public var errorDescription: String? {
        switch self {
        case .notRunning: "AskChats is not running."
        case .closed: "The connection to AskChats was closed."
        case .timedOut: "AskChats did not answer in time."
        case .tooLarge: "The message is too large."
        case .badPath: "The connection file could not be used."
        case .refused(let reason): reason
        }
    }
}

/// Length-prefixed messages over file descriptors. The framing (four bytes, little-endian, then JSON)
/// is the one browsers use for native messaging, so a message can pass through unchanged.
public final class LinkChannel: @unchecked Sendable {
    public static let sizeLimit = 64 * 1024 * 1024

    private let input: Int32
    private let output: Int32
    private let writing = NSLock()

    public init(input: Int32, output: Int32) { self.input = input; self.output = output }

    /// Blocks until a whole message is there. `nil` when the other side has closed.
    public func receive() throws -> Data? {
        guard let header = try read(4) else { return nil }
        let size = header.withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self))) }
        guard size <= Self.sizeLimit else { throw LinkError.tooLarge }
        guard size > 0 else { return Data() }
        guard let body = try read(size) else { throw LinkError.closed }
        return body
    }

    public func send(_ body: Data) throws {
        guard body.count <= Self.sizeLimit else { throw LinkError.tooLarge }
        var message = withUnsafeBytes(of: UInt32(body.count).littleEndian) { Data($0) }
        message.append(body)
        writing.lock()
        defer { writing.unlock() }
        try message.withUnsafeBytes { bytes in
            var sent = 0
            while sent < bytes.count {
                let count = Darwin.write(output, bytes.baseAddress! + sent, bytes.count - sent)
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { throw LinkError.closed }
                sent += count
            }
        }
    }

    /// Wakes a blocked `receive`. For sockets only.
    func shutDown() { Darwin.shutdown(input, SHUT_RDWR) }
    func closeDescriptors() {
        Darwin.close(input)
        if output != input { Darwin.close(output) }
    }

    /// `nil` when the stream ends before the first byte.
    private func read(_ count: Int) throws -> Data? {
        var data = Data(count: count)
        var filled = 0
        while filled < count {
            let got = data.withUnsafeMutableBytes { Darwin.read(input, $0.baseAddress! + filled, count - filled) }
            if got < 0, errno == EINTR { continue }
            if got <= 0 {
                if filled == 0 { return nil }
                throw LinkError.closed
            }
            filled += got
        }
        return data
    }
}
