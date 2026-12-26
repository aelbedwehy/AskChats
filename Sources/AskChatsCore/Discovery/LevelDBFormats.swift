import Foundation

/// One write or deletion found in a table or a log.
struct LevelDBRecord {
    var key: Data
    var sequence: UInt64
    /// `nil` is a deletion.
    var value: Data?
}

/// The sorted table format (`.ldb`, `.sst`). Checksums are not verified.
enum LevelDBTable {
    private static let footerLength = 48
    private static let magic: UInt64 = 0xdb47_7524_8b80_fb57

    static func read(_ bytes: [UInt8], _ visit: (LevelDBRecord) -> Void) throws {
        guard bytes.count >= footerLength else { throw LevelDBError.corrupt("table too short") }
        var tail = ByteReader(bytes, from: bytes.count - 8)
        guard try tail.fixed(8) == magic else { throw LevelDBError.corrupt("not a table") }
        var footer = ByteReader(bytes, from: bytes.count - footerLength)
        _ = try handle(&footer)
        let index = try handle(&footer)
        for (_, value) in try entries(block(bytes, at: index)) {
            var reader = ByteReader([UInt8](value))
            let data = try block(bytes, at: handle(&reader))
            for (key, value) in try entries(data) { visit(try record(internalKey: key, value: value)) }
        }
    }

    private static func handle(_ reader: inout ByteReader) throws -> (offset: Int, size: Int) {
        (try reader.length(), try reader.length())
    }

    private static func block(_ file: [UInt8], at handle: (offset: Int, size: Int)) throws -> [UInt8] {
        var reader = ByteReader(file, from: handle.offset)
        guard reader.offset == handle.offset else { throw LevelDBError.corrupt("block outside the file") }
        let stored = try reader.take(handle.size)
        switch try reader.byte() {
        case 0: return Array(stored)
        case 1: return try Snappy.decompress(Data(stored))
        default: throw LevelDBError.corrupt("unsupported compression")
        }
    }

    private static func entries(_ block: [UInt8]) throws -> [(Data, Data)] {
        guard block.count >= 4 else { throw LevelDBError.corrupt("block too short") }
        var count = ByteReader(block, from: block.count - 4)
        let restarts = Int(try count.fixed(4))
        guard restarts <= (block.count - 4) / 4 else { throw LevelDBError.corrupt("bad restart count") }
        var reader = ByteReader(block, to: block.count - 4 - restarts * 4)
        var key: [UInt8] = [], result: [(Data, Data)] = []
        while !reader.isAtEnd {
            let shared = try reader.length(), added = try reader.length(), valueLength = try reader.length()
            guard shared <= key.count else { throw LevelDBError.corrupt("bad shared prefix") }
            key.removeSubrange(shared...)
            key.append(contentsOf: try reader.take(added))
            result.append((Data(key), Data(try reader.take(valueLength))))
        }
        return result
    }

    private static func record(internalKey: Data, value: Data) throws -> LevelDBRecord {
        guard internalKey.count >= 8 else { throw LevelDBError.corrupt("key too short") }
        var reader = ByteReader([UInt8](internalKey.suffix(8)))
        let trailer = try reader.fixed(8)
        let isDeletion = trailer & 0xff == 0
        return LevelDBRecord(key: Data(internalKey.dropLast(8)), sequence: trailer >> 8, value: isDeletion ? nil : value)
    }
}

/// The write-ahead log (`.log`): write batches framed into 32 KiB blocks.
enum LevelDBLog {
    private static let blockLength = 32768
    private static let headerLength = 7

    /// A record cut off at the end of the file is skipped: the browser may be writing it right now.
    static func read(_ bytes: [UInt8], _ visit: (LevelDBRecord) -> Void) throws {
        var offset = 0, pending: [UInt8]?
        while offset + headerLength <= bytes.count {
            let room = blockLength - offset % blockLength
            if room < headerLength { offset += room; continue }
            var header = ByteReader(bytes, from: offset + 4)
            let length = Int(try header.fixed(2)), type = try header.byte()
            if type == 0, length == 0 { offset += room; continue }
            guard length <= room - headerLength else { throw LevelDBError.corrupt("record crosses its block") }
            guard length <= header.remaining else { return }
            let fragment = try header.take(length)
            offset += headerLength + length
            switch type {
            case 1: try batch(Array(fragment), visit); pending = nil
            case 2: pending = Array(fragment)
            case 3: pending?.append(contentsOf: fragment)
            case 4:
                if var whole = pending { whole.append(contentsOf: fragment); try batch(whole, visit) }
                pending = nil
            default: throw LevelDBError.corrupt("unknown record type")
            }
        }
    }

    private static func batch(_ bytes: [UInt8], _ visit: (LevelDBRecord) -> Void) throws {
        var reader = ByteReader(bytes)
        let first = try reader.fixed(8), count = try reader.fixed(4)
        guard first < 1 << 56 else { throw LevelDBError.corrupt("bad sequence number") }
        for index in 0..<count {
            let type = try reader.byte()
            guard type <= 1 else { throw LevelDBError.corrupt("unknown operation") }
            let key = Data(try reader.prefixed())
            let value = type == 1 ? Data(try reader.prefixed()) : nil
            visit(LevelDBRecord(key: key, sequence: first + index, value: value))
        }
    }
}
