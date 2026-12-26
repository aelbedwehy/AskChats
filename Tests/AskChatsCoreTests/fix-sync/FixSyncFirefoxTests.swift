import Foundation
import Testing
@testable import AskChatsCore

private let me = "201000000001"
private let profile = "Library/Application Support/Firefox/Profiles/a.work/storage/default/https+++web.whatsapp.com"

private func connectedBefore() -> FirefoxMemory {
    let memory = FirefoxMemory.inProcess()
    memory.remember()
    return memory
}

private func firefoxSource(_ readiness: Readiness) -> DetectedSource {
    DetectedSource(id: "org.mozilla.firefox/x", kind: .firefox, appName: "Firefox", bundleID: "org.mozilla.firefox",
                   account: accountA, readiness: readiness)
}

private func freshen(
    _ reader: SetupFakeReader, _ opener: SetupFakeOpener, _ source: DetectedSource = firefoxSource(.needsConnection)
) async throws -> Freshness {
    let clock = reader.clock
    return try await Freshener(opener: opener, now: { clock.now }, sleep: { clock.advance($0) })
        .bringUpToDate(source, reader: reader)
}

@Suite struct FixSyncFirefoxTests {
    private func readiness(_ memory: FirefoxMemory, helper: Bool, running: Bool = true) async throws -> [Readiness] {
        let home = try TempFolder()
        try home.folder(profile)
        let scanner = EmbeddedWhatsAppScanner(
            environment: environment(home, running: running ? ["org.mozilla.firefox"] : []),
            firefox: FirefoxBridge(memory: memory), helperInstalled: { helper })
        return await scanner.scan().map(\.readiness)
    }

    @Test func aRunningFirefoxThatHadTheAddOnOnlyNeedsWaitingFor() async throws {
        #expect(try await readiness(connectedBefore(), helper: true) == [.needsConnection])
        #expect(try await readiness(connectedBefore(), helper: false) == [.needsSetting(FirefoxSetup.extensionSteps)])
        #expect(try await readiness(.inProcess(), helper: true) == [.needsSetting(FirefoxSetup.extensionSteps)])
        #expect(try await readiness(connectedBefore(), helper: true, running: false) == [.needsAppOpen])
        #expect(firefoxSource(.needsConnection).canSync)
    }

    @Test func theBridgeRemembersThatTheAddOnCalledIn() async throws {
        let memory = FirefoxMemory.inProcess()
        let bridge = FirefoxBridge(memory: memory)
        #expect(!bridge.hasConnectedBefore)
        let connection = try await FakeFirefoxProfile(tabs: [:]).connect(to: bridge)
        #expect(await firefoxEventually { await bridge.isConnected })
        await connection.close()
        // Another launch of the app, with the same memory.
        #expect(FirefoxBridge(memory: memory).hasConnectedBefore)
    }

    @Test func theReaderSaysToWaitRatherThanToSetUp() async throws {
        let reader = WebTabReader(
            firefox: FirefoxBridge(memory: connectedBefore()), expected: accountA, isRunning: { _ in true })
        await #expect(throws: SourceError.notReady(.needsConnection)) { try await reader.currentAccount() }
    }

    @Test func waitsSeventyFiveSecondsForTheAddOnAndOpensNoTab() async throws {
        let opener = SetupFakeOpener()
        var reader = SetupFakeReader()
        reader.account = { time in
            if time < 60 { throw SourceError.notReady(.needsConnection) }
            return accountA
        }
        #expect(try await freshen(reader, opener).isUpToDate)
        #expect(await opener.opened == 0)

        var never = SetupFakeReader()
        never.account = { _ in throw SourceError.notReady(.needsConnection) }
        await #expect(throws: SourceError.notReady(.needsConnection)) { try await freshen(never, opener) }
        #expect((75...78).contains(never.clock.elapsed))
        #expect(await opener.opened == 0)
    }

    @Test func aClosedFirefoxIsOpenedOnceAndThenWaitedFor() async throws {
        let opener = SetupFakeOpener(running: false)
        var reader = SetupFakeReader()
        reader.account = { time in
            if time == 0 { throw SourceError.notReady(.needsAppOpen) }
            if time < 60 { throw SourceError.notReady(.needsConnection) }
            return accountA
        }
        #expect(try await freshen(reader, opener, firefoxSource(.needsAppOpen)).isUpToDate)
        #expect(await opener.opened == 1)
    }

    @Test func aWrapperAppIsToldToSyncNotToBackUp() async throws {
        let home = try TempFolder()
        try home.chromiumProfile("Library/Application Support/wrapper/Partitions/one", number: me)
        let found = await EmbeddedWhatsAppScanner(environment: environment(home), firefox: FirefoxBridge()).scan()
        guard case .notSupportedYet(let text) = found.first?.readiness else {
            Issue.record("expected notSupportedYet")
            return
        }
        #expect(text.contains("to sync it") && !text.contains("back it up"))
    }
}
