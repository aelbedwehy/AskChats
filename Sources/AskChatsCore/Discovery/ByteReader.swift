import Foundation

public enum LevelDBError: Error, Equatable, LocalizedError {
    case unreadable(String)
    case corrupt(String)

    public var errorDescription: String? {
        switch self {
        case .unreadable(let what): "Could not read the browser's storage: \(what)"
        case .corrupt(let what): "The browser's storage is damaged: \(what)"
        }
    }
}

/// Bounds-checked reading of LevelDB's little-endian and varint encodings.
struct ByteReader {
    let bytes: [UInt8]
    private(set) var offset: Int
    let end: Int

    init(_ bytes: [UInt8], from start: Int = 0, to end: Int? = nil) {
        self.bytes = bytes
        self.end = min(end ?? bytes.count, bytes.count)
        self.offset = min(max(start, 0), self.end)
    }

    var remaining: Int { end - offset }
    var isAtEnd: Bool { offset >= end }

    mutating func byte() throws -> UInt8 {
        guard offset < end else { throw LevelDBError.corrupt("unexpected end") }
        defer { offset += 1 }
        return bytes[offset]
    }

    mutating func take(_ count: Int) throws -> ArraySlice<UInt8> {
        guard count >= 0, count <= remaining else { throw LevelDBError.corrupt("length out of range") }
        defer { offset += count }
        return bytes[offset..<offset + count]
    }

    mutating func fixed(_ width: Int) throws -> UInt64 {
        var value: UInt64 = 0
        for (index, byte) in try take(width).enumerated() { value |= UInt64(byte) << (8 * index) }
        return value
    }

    mutating func varint() throws -> UInt64 {
        var value: UInt64 = 0
        for shift in stride(from: 0, to: 64, by: 7) {
            let next = try byte()
            value |= UInt64(next & 0x7f) << shift
            if next < 0x80 { return value }
        }
        throw LevelDBError.corrupt("varint too long")
    }

    /// A varint used as a length or offset.
    mutating func length() throws -> Int {
        let value = try varint()
        guard value <= UInt64(Int32.max) else { throw LevelDBError.corrupt("length too large") }
        return Int(value)
    }

    mutating func prefixed() throws -> ArraySlice<UInt8> { try take(length()) }
}
