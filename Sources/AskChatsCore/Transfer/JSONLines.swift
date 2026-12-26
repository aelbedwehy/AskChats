import Foundation

/// Writes one JSON value per line without holding the file in memory.
final class LineWriter {
    private let handle: FileHandle
    private let encoder = TransferCoding.encoder()
    private(set) var count = 0

    init(url: URL) throws {
        guard FileManager.default.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
        }
        handle = try FileHandle(forWritingTo: url)
    }

    func write(_ value: some Encodable) throws {
        try autoreleasepool {
            var data = try encoder.encode(value)
            data.append(0x0A)
            try handle.write(contentsOf: data)
        }
        count += 1
    }

    func close() throws { try handle.close() }
}

enum LineReader {
    private static let chunkSize = 64 * 1024
    private static let maximumLineSize = 16 * 1024 * 1024

    /// Calls `body` with each line and its number, starting at 1.
    static func forEachLine(of url: URL, name: String, _ body: (Data, Int) throws -> Void) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var pending = Data()
        var number = 0

        /// Returns `false` at the end of the file.
        func readChunk() throws -> Bool {
            guard let chunk = try handle.read(upToCount: chunkSize), !chunk.isEmpty else { return false }
            var start = chunk.startIndex
            while let end = chunk[start...].firstIndex(of: 0x0A) {
                pending.append(chunk[start..<end])
                number += 1
                try body(pending, number)
                pending.removeAll(keepingCapacity: true)
                start = chunk.index(after: end)
            }
            pending.append(chunk[start...])
            guard pending.count <= maximumLineSize else {
                throw TransferError.badLine(file: name, line: number + 1, reason: "the line is too long")
            }
            return true
        }

        while try autoreleasepool(invoking: readChunk) {}
        if !pending.isEmpty { try body(pending, number + 1) }
    }
}
