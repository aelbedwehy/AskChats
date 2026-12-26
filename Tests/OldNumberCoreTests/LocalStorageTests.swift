import Testing
@testable import OldNumberCore

private func put(_ name: String, _ value: Data?) -> LevelDBWriter.Op {
    LevelDBWriter.Op(key: LevelDBWriter.storageKey(name), value: value)
}

private func number(_ files: [(String, Data)]) throws -> AccountID? {
    let folder = try TempFolder()
    for (name, data) in files { try folder.file(name, data) }
    return WhatsAppLocalStorage.account(inLevelDB: folder.url)
}

private func log(_ ops: [LevelDBWriter.Op], sequence: UInt64 = 1) -> (String, Data) {
    ("000003.log", LevelDBWriter.log([LevelDBWriter.batch(ops, sequence: sequence)]))
}

@Suite struct LocalStorageTests {
    @Test func readsLatin1AndUTF16Values() throws {
        let latin = try number([log([put("last-wid-md", LevelDBWriter.latin1Value("\"201000000001:12@c.us\""))])])
        let wide = try number([log([put("last-wid", LevelDBWriter.utf16Value("\"201000000002@c.us\""))])])
        #expect(latin == account("201000000001"))
        #expect(wide == account("201000000002"))
    }

    @Test func prefersTheMultiDeviceKey() throws {
        let found = try number([log([
            put("last-wid", LevelDBWriter.latin1Value("\"201000000002@c.us\"")),
            put("last-wid-md", LevelDBWriter.latin1Value("\"201000000001:1@c.us\"")),
        ])])
        #expect(found == account("201000000001"))
    }

    @Test func readsFromACompressedTableAndHonoursALaterLogout() throws {
        let table = LevelDBWriter.table(
            [put("last-wid-md", LevelDBWriter.latin1Value("\"201000000001:1@c.us\""))], sequence: 5, compress: true)
        #expect(try number([("000005.ldb", table)]) == account("201000000001"))
        #expect(try number([("000005.ldb", table), log([put("last-wid-md", nil)], sequence: 9)]) == nil)
    }

    @Test func ignoresOtherSites() throws {
        let other = LevelDBWriter.Op(
            key: LevelDBWriter.storageKey("last-wid-md", origin: "https://web.whatsapp.com.example.org"),
            value: LevelDBWriter.latin1Value("\"201000000009@c.us\""))
        #expect(try number([log([other])]) == nil)
    }

    @Test func damagedOrMissingStorageGivesNoNumber() throws {
        #expect(try number([("000005.ldb", Data([1, 2, 3]))]) == nil)
        #expect(WhatsAppLocalStorage.account(inLevelDB: URL(fileURLWithPath: "/nonexistent/onr")) == nil)
    }
}
