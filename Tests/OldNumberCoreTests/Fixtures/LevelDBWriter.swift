import Foundation

/// Writes just enough of LevelDB's table and log formats to test the reader.
enum LevelDBWriter {
    struct Op {
        var key: Data
        /// `nil` is a deletion.
        var value: Data?
    }

    static func varint(_ value: Int) -> Data {
        var rest = UInt64(value), out = Data()
        while rest >= 0x80 { out.append(UInt8(rest & 0x7f) | 0x80); rest >>= 7 }
        out.append(UInt8(rest))
        return out
    }

    static func fixed(_ value: UInt64, bytes: Int) -> Data {
        Data((0..<bytes).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) })
    }

    // MARK: Snappy

    /// Literals, plus a copy for any four or more bytes seen before, so decoding copies is exercised.
    static func snappy(_ input: Data) -> Data {
        let bytes = [UInt8](input)
        var out = varint(bytes.count), literal: [UInt8] = [], index = 0
        func flush() {
            guard !literal.isEmpty else { return }
            let length = literal.count - 1
            if length < 60 { out.append(UInt8(length << 2)) } else {
                out.append(61 << 2); out.append(fixed(UInt64(length), bytes: 2))
            }
            out.append(contentsOf: literal); literal = []
        }
        while index < bytes.count {
            let match = longestMatch(bytes, at: index)
            if match.length >= 4 {
                flush()
                out.append(UInt8((match.length - 1) << 2) | 2)
                out.append(fixed(UInt64(match.offset), bytes: 2))
                index += match.length
            } else {
                literal.append(bytes[index]); index += 1
            }
        }
        flush()
        return out
    }

    private static func longestMatch(_ bytes: [UInt8], at index: Int) -> (offset: Int, length: Int) {
        var best = (offset: 0, length: 0)
        for start in max(0, index - 2000)..<index {
            var length = 0
            while length < 64, index + length < bytes.count, bytes[start + length] == bytes[index + length] { length += 1 }
            if length > best.length { best = (index - start, length) }
        }
        return best
    }

    // MARK: Tables

    private static func block(_ entries: [(Data, Data)]) -> Data {
        var out = Data(), previous = Data(), restarts: [Int] = []
        for (index, entry) in entries.enumerated() {
            var shared = 0
            if index % 4 == 0 { restarts.append(out.count) } else {
                while shared < min(previous.count, entry.0.count), [UInt8](previous)[shared] == [UInt8](entry.0)[shared] { shared += 1 }
            }
            out.append(varint(shared)); out.append(varint(entry.0.count - shared)); out.append(varint(entry.1.count))
            out.append(entry.0.dropFirst(shared)); out.append(entry.1)
            previous = entry.0
        }
        if restarts.isEmpty { restarts = [0] }
        for restart in restarts { out.append(fixed(UInt64(restart), bytes: 4)) }
        out.append(fixed(UInt64(restarts.count), bytes: 4))
        return out
    }

    private static func append(_ contents: Data, to file: inout Data, compress: Bool) -> Data {
        let stored = compress ? snappy(contents) : contents
        let handle = varint(file.count) + varint(stored.count)
        file.append(stored); file.append(compress ? 1 : 0); file.append(fixed(0, bytes: 4))
        return handle
    }

    /// A table whose first op has `sequence`, the next `sequence + 1`, and so on.
    static func table(_ ops: [Op], sequence: UInt64, compress: Bool = false, entriesPerBlock: Int = 8) -> Data {
        var file = Data(), index: [(Data, Data)] = []
        let entries: [(Data, Data)] = ops.enumerated().map { offset, op in
            let trailer = (sequence + UInt64(offset)) << 8 | (op.value == nil ? 0 : 1)
            return (op.key + fixed(trailer, bytes: 8), op.value ?? Data())
        }.sorted { $0.0.lexicographicallyPrecedes($1.0) }
        for start in stride(from: 0, to: entries.count, by: entriesPerBlock) {
            let chunk = Array(entries[start..<min(start + entriesPerBlock, entries.count)])
            let handle = append(block(chunk), to: &file, compress: compress)
            if let last = chunk.last { index.append((last.0, handle)) }
        }
        let metaindex = append(block([]), to: &file, compress: false)
        let indexHandle = append(block(index), to: &file, compress: false)
        var footer = metaindex + indexHandle
        footer.append(Data(count: 40 - footer.count))
        footer.append(fixed(0xdb47_7524_8b80_fb57, bytes: 8))
        return file + footer
    }

    // MARK: Logs

    static func batch(_ ops: [Op], sequence: UInt64) -> Data {
        var out = fixed(sequence, bytes: 8) + fixed(UInt64(ops.count), bytes: 4)
        for op in ops {
            out.append(op.value == nil ? 0 : 1)
            out.append(varint(op.key.count)); out.append(op.key)
            if let value = op.value { out.append(varint(value.count)); out.append(value) }
        }
        return out
    }

    /// Frames records into 32 KiB blocks, splitting them where they cross a boundary.
    static func log(_ records: [Data]) -> Data {
        var out = Data()
        for record in records {
            var rest = record, isFirst = true
            repeat {
                var room = 32768 - out.count % 32768
                if room < 7 { out.append(Data(count: room)); room = 32768 }
                let fragment = rest.prefix(room - 7)
                rest = rest.dropFirst(fragment.count)
                let type: UInt8 = isFirst ? (rest.isEmpty ? 1 : 2) : (rest.isEmpty ? 4 : 3)
                out.append(fixed(0, bytes: 4)); out.append(fixed(UInt64(fragment.count), bytes: 2)); out.append(type)
                out.append(fragment)
                isFirst = false
            } while !rest.isEmpty
        }
        return out
    }

    // MARK: Chromium Local Storage

    static func storageKey(_ name: String, origin: String = "https://web.whatsapp.com") -> Data {
        Data("_\(origin)".utf8) + Data([0, 1]) + Data(name.utf8)
    }

    static func latin1Value(_ text: String) -> Data { Data([1]) + Data(text.utf8) }

    static func utf16Value(_ text: String) -> Data {
        Data([0]) + (text.data(using: .utf16LittleEndian) ?? Data())
    }
}
