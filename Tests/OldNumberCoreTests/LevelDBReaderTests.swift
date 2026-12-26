import Testing
@testable import OldNumberCore

private typealias Writer = LevelDBWriter

private func op(_ key: String, _ value: String?) -> Writer.Op {
    Writer.Op(key: Data(key.utf8), value: value.map { Data($0.utf8) })
}

private func read(_ folder: TempFolder) throws -> [String: String] {
    let entries = try LevelDBReader(folder: folder.url).entries()
    return Dictionary(uniqueKeysWithValues: entries.map {
        (String(decoding: $0.key, as: UTF8.self), String(decoding: $0.value, as: UTF8.self))
    })
}

@Suite struct LevelDBReaderTests {
    @Test func readsPlainAndCompressedTables() throws {
        let folder = try TempFolder()
        let ops = (0..<40).map { op("key-\($0)", String(repeating: "value-\($0) ", count: 5)) }
        try folder.file("000005.ldb", Writer.table(ops, sequence: 1))
        try folder.file("000007.ldb", Writer.table([op("zipped", "abcabcabcabcabcabc")], sequence: 100, compress: true))
        let found = try read(folder)
        #expect(found.count == 41)
        #expect(found["key-17"] == String(repeating: "value-17 ", count: 5))
        #expect(found["zipped"] == "abcabcabcabcabcabc")
    }

    @Test func newestSequenceWinsAcrossFilesAndDeletionsRemove() throws {
        let folder = try TempFolder()
        try folder.file("000009.ldb", Writer.table([op("a", "old"), op("b", "kept"), op("c", "doomed")], sequence: 10))
        try folder.file("000003.log", Writer.log([
            Writer.batch([op("a", "new"), op("c", nil)], sequence: 20),
            Writer.batch([op("d", "later")], sequence: 30),
        ]))
        #expect(try read(folder) == ["a": "new", "b": "kept", "d": "later"])
    }

    @Test func aHigherSequenceInATableBeatsTheLog() throws {
        let folder = try TempFolder()
        try folder.file("000003.log", Writer.log([Writer.batch([op("a", "older")], sequence: 1)]))
        try folder.file("000004.ldb", Writer.table([op("a", "newer")], sequence: 50))
        #expect(try read(folder) == ["a": "newer"])
    }

    @Test func joinsLogRecordsSplitOverBlocks() throws {
        let folder = try TempFolder()
        let long = String(repeating: "x", count: 100_000)
        try folder.file("000003.log", Writer.log([Writer.batch([op("big", long), op("small", "s")], sequence: 1)]))
        let found = try read(folder)
        #expect(found["big"] == long)
        #expect(found["small"] == "s")
    }

    @Test func ignoresAHalfWrittenTailOfTheLog() throws {
        let folder = try TempFolder()
        let log = Writer.log([Writer.batch([op("a", "1")], sequence: 1), Writer.batch([op("b", "2")], sequence: 2)])
        try folder.file("000003.log", log.dropLast(3))
        #expect(try read(folder) == ["a": "1"])
    }

    @Test func keepsOnlyTheKeysAsked() throws {
        let folder = try TempFolder()
        try folder.file("000003.log", Writer.log([Writer.batch([op("yes", "1"), op("no", "2")], sequence: 1)]))
        let entries = try LevelDBReader(folder: folder.url).entries { $0 == Data("yes".utf8) }
        #expect(entries.count == 1)
    }

    @Test func truncatedTableThrowsInsteadOfCrashing() throws {
        let table = Writer.table((0..<30).map { op("k\($0)", "v\($0)") }, sequence: 1, compress: true)
        for length in [0, 1, 20, 47, 48, table.count / 2, table.count - 1] {
            let folder = try TempFolder()
            try folder.file("000005.ldb", table.prefix(length))
            #expect(throws: LevelDBError.self) { try read(folder) }
        }
    }

    @Test func randomDamageNeverCrashes() throws {
        let table = Writer.table((0..<30).map { op("k\($0)", "value \($0) value") }, sequence: 1, compress: true)
        let log = Writer.log([Writer.batch((0..<30).map { op("k\($0)", "v") }, sequence: 1)])
        var generator = SeededGenerator(seed: 7)
        let folder = try TempFolder()
        for _ in 0..<300 {
            for (name, original) in [("000005.ldb", table), ("000006.log", log)] {
                var damaged = [UInt8](original)
                for _ in 0..<Int.random(in: 1...6, using: &generator) {
                    damaged[Int.random(in: 0..<damaged.count, using: &generator)] = .random(in: 0...255, using: &generator)
                }
                try folder.file(name, Data(damaged))
            }
            _ = try? LevelDBReader(folder: folder.url).entries()
        }
    }

    @Test func snappyRejectsBadInput() {
        #expect(throws: LevelDBError.self) { try Snappy.decompress(Data([0xff, 0xff, 0xff, 0xff, 0x7f])) }
        #expect(throws: LevelDBError.self) { try Snappy.decompress(Data([4, 0x01, 0x05])) }
        #expect(throws: LevelDBError.self) { try Snappy.decompress(Data([10, 0x00, 0x41])) }
    }

    @Test func aMissingFolderThrows() {
        let reader = LevelDBReader(folder: URL(fileURLWithPath: "/nonexistent/onr"))
        #expect(throws: LevelDBError.self) { try reader.entries() }
    }
}

struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state ^ (state >> 33)
    }
}
