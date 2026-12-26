import Testing
@testable import OldNumberCore

private let me = "201000000001", other = "201000000002", third = "201000000003"

private func scan(_ memberships: [[String]]) async throws -> [DetectedSource] {
    let home = try TempFolder()
    let database = try ChatStorageFixture(at: home.url.appendingPathComponent(ChatStorageFixture.path))
    try database.groups(memberships)
    return await MacAppScanner(environment: environment(home)).scan()
}

@Suite struct MacAppScannerTests {
    @Test func theMemberFarAheadIsTheOwner() async throws {
        let found = try await scan([[me, other], [me, third], [me, other], [me]])
        #expect(found.map(\.account) == [account(me)])
        #expect(found.first?.kind == .whatsAppMacApp)
        #expect(found.first?.readiness == .ready)
        #expect(found.first?.id == "net.whatsapp.WhatsApp")
        #expect(found.first?.dataLocation?.lastPathComponent == "ChatStorage.sqlite")
    }

    @Test(arguments: [
        // A tie, a lead that is too small, too few groups, and a leader missing from most groups.
        [[me, other], [me, other], [me, other]],
        [[me, other], [me, other], [me, other], [me, other], [me]],
        [[me], [me]],
        [[me], [me], [me], [other], [third], [other], [third]],
    ])
    func leavesTheNumberUnknownWhenNoOneIsClearlyAhead(memberships: [[String]]) async throws {
        #expect(try await scan(memberships).map(\.account) == [nil])
    }

    /// Seen on a real Mac: the owner is listed by number and, in slightly fewer groups, by a private lid.
    @Test(arguments: [(strangerGroups: 1, isFound: true), (strangerGroups: 4, isFound: false)])
    func theOwnersOwnLidIsNotARival(strangerGroups: Int, isFound: Bool) async throws {
        let home = try TempFolder()
        let database = try ChatStorageFixture(at: home.url.appendingPathComponent(ChatStorageFixture.path))
        for group in 1...5 {
            try database.session(group, "2010000000-\(group)@g.us", "G")
            try database.member(group * 10, session: group, "\(me)@s.whatsapp.net")
            if group < 5 { try database.member(group * 10 + 1, session: group, "99887766554433@lid") }
            if group <= strangerGroups { try database.member(group * 10 + 2, session: group, "11223344556677@lid") }
        }
        let found = await MacAppScanner(environment: environment(home)).scan()
        #expect(found.map(\.account) == [isFound ? account(me) : nil])
    }

    @Test func aHiddenIdentityIsNeverTakenForANumber() async throws {
        let home = try TempFolder()
        let database = try ChatStorageFixture(at: home.url.appendingPathComponent(ChatStorageFixture.path))
        for group in 0..<4 {
            try database.session(group + 1, "2010000000-\(group)@g.us", "G")
            try database.member(group + 1, session: group + 1, "99887766554433@lid")
        }
        let found = await MacAppScanner(environment: environment(home)).scan()
        #expect(found.map(\.account) == [nil])
    }

    @Test func nothingWhenTheAppWasNeverThere() async throws {
        #expect(await MacAppScanner(environment: environment(try TempFolder())).scan().isEmpty)
    }

    @Test func explainsHowToGrantAccess() async throws {
        let home = try TempFolder()
        let url = home.url.appendingPathComponent(ChatStorageFixture.path)
        _ = try ChatStorageFixture(at: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
        let found = await MacAppScanner(environment: environment(home)).scan()
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        guard case .needsPermission(let text) = found.first?.readiness else {
            Issue.record("expected needsPermission"); return
        }
        #expect(text.contains("Full Disk Access"))
    }

    @Test func anUnfamiliarDatabaseIsReportedNotGuessed() async throws {
        let home = try TempFolder()
        try home.file(ChatStorageFixture.path, Data("not a database".utf8))
        let found = await MacAppScanner(environment: environment(home)).scan()
        #expect(found.first?.account == nil)
        guard case .notSupportedYet = found.first?.readiness else { Issue.record("expected notSupportedYet"); return }
    }
}
