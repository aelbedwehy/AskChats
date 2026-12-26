import Foundation

/// Decoder for raw (unframed) Snappy blocks.
enum Snappy {
    static let maximumLength = 64 * 1024 * 1024

    static func decompress(_ data: Data) throws -> [UInt8] {
        var reader = ByteReader([UInt8](data))
        let expected = try reader.length()
        guard expected <= maximumLength else { throw LevelDBError.corrupt("block too large") }
        var out: [UInt8] = []
        out.reserveCapacity(expected)
        while !reader.isAtEnd {
            let tag = try reader.byte()
            if tag & 3 == 0 {
                out.append(contentsOf: try reader.take(literalLength(tag, &reader)))
            } else {
                let copy = try copyRange(tag, &reader)
                try append(copy, to: &out, limit: expected)
            }
            guard out.count <= expected else { throw LevelDBError.corrupt("block longer than declared") }
        }
        guard out.count == expected else { throw LevelDBError.corrupt("block shorter than declared") }
        return out
    }

    private static func literalLength(_ tag: UInt8, _ reader: inout ByteReader) throws -> Int {
        let short = Int(tag >> 2)
        guard short >= 60 else { return short + 1 }
        return Int(try reader.fixed(short - 59)) + 1
    }

    private static func copyRange(_ tag: UInt8, _ reader: inout ByteReader) throws -> (offset: Int, length: Int) {
        switch tag & 3 {
        case 1: (Int(tag >> 5) << 8 | Int(try reader.byte()), Int((tag >> 2) & 7) + 4)
        case 2: (Int(try reader.fixed(2)), Int(tag >> 2) + 1)
        default: (Int(try reader.fixed(4)), Int(tag >> 2) + 1)
        }
    }

    private static func append(_ copy: (offset: Int, length: Int), to out: inout [UInt8], limit: Int) throws {
        guard copy.offset > 0, copy.offset <= out.count, out.count + copy.length <= limit else {
            throw LevelDBError.corrupt("bad back reference")
        }
        // Byte by byte: a copy may overlap the bytes it is producing.
        var source = out.count - copy.offset
        for _ in 0..<copy.length {
            out.append(out[source])
            source += 1
        }
    }
}
