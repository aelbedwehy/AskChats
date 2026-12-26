import Foundation
import Testing
@testable import AskChatsCore

private let url = "https://web.whatsapp.com/"
private let chrome = "com.google.Chrome"

private func open(
    _ source: DetectedSource, running: Bool = true, tabs: TabLookup = .tabs([]), hasOpenTab: Bool = false
) async throws -> (OpenOutcome, [[String]]) {
    let launcher = SetupFakeLauncher()
    let opener = SourceOpener(
        launcher: launcher, isRunning: { _ in running }, tabs: FakeTabLookup(fallback: tabs),
        hasOpenTab: { _ in hasOpenTab })
    let outcome = try await opener.open(source)
    return (outcome, await launcher.runs)
}

private func folder(_ path: String) -> URL { URL(fileURLWithPath: path, isDirectory: true) }

@Suite struct SetupOpenerTests {
    @Test func opensChromeInTheRightProfileBehindOtherWindows() async throws {
        let source = setupSource(profile: "Profile 2", folder: folder("/x/Chrome/Profile 2"))
        let (outcome, runs) = try await open(source, tabs: .tabs([WhatsAppTab(id: "1", number: accountB)]))
        #expect(outcome == .opened)
        #expect(runs == [["/usr/bin/open", "-g", "-n", "-b", chrome, "--args", "--profile-directory=Profile 2", url]])
    }

    @Test(arguments: [accountA, nil] as [AccountID?])
    func neverOpensASecondTab(number: AccountID?) async throws {
        let (outcome, runs) = try await open(setupSource(), tabs: .tabs([WhatsAppTab(id: "1", number: number)]))
        #expect(outcome == (number == nil ? .unreadableTab : .alreadyOpen) && runs.isEmpty)
    }

    @Test func opensWhenItCannotLookOrTheBrowserIsClosed() async throws {
        let tab = TabLookup.tabs([WhatsAppTab(id: "1", number: accountA)])
        #expect(try await open(setupSource(), tabs: .unknown).0 == .opened)
        #expect(try await open(setupSource(), running: false, tabs: tab).0 == .opened)
    }

    @Test func operasFirstProfileHasNoNameToPass() async throws {
        let source = setupSource(bundleID: "com.operasoftware.Opera", folder: folder("/x/com.operasoftware.Opera"))
        let (_, runs) = try await open(source)
        #expect(runs.first?.contains { $0.hasPrefix("--profile-directory") } == false)
        let side = setupSource(profile: "abc", folder: folder("/x/Opera/_side_profiles/abc"))
        await #expect(throws: SourceError.self) { try await open(side) }
    }

    @Test func opensSafariTheMacAppAndAFirefoxProfile() async throws {
        let safari = setupSource(.safari, bundleID: "com.apple.Safari", profile: nil)
        #expect(try await open(safari).1 == [["/usr/bin/open", "-g", "-b", "com.apple.Safari", url]])
        let app = setupSource(.whatsAppMacApp, bundleID: "net.whatsapp.WhatsApp", profile: nil)
        #expect(try await open(app, running: false).1 == [["/usr/bin/open", "-g", "-b", "net.whatsapp.WhatsApp"]])
        #expect(try await open(app).0 == .alreadyOpen)
        let firefox = setupSource(
            .firefox, bundleID: "org.mozilla.firefox", profile: "aaa.default",
            folder: folder("/x/Firefox/Profiles/aaa.default/storage/default/https+++web.whatsapp.com"))
        #expect(try await open(firefox).1 == [[
            "/usr/bin/open", "-g", "-n", "-b", "org.mozilla.firefox", "--args",
            "--profile", "/x/Firefox/Profiles/aaa.default", url,
        ]])
        #expect(try await open(firefox, hasOpenTab: true).1.isEmpty)
    }

    @Test func usesTheFirefoxEditionThatIsRunning() async throws {
        let launcher = SetupFakeLauncher()
        let edition = "org.mozilla.firefoxdeveloperedition"
        let opener = SourceOpener(launcher: launcher, isRunning: { $0 == edition }, tabs: FakeTabLookup())
        let source = setupSource(.firefox, bundleID: "org.mozilla.firefox", profile: nil)
        #expect(await opener.isRunning(source))
        try await opener.open(source)
        #expect(await launcher.runs.first?.contains(edition) == true)
    }

    @Test func wrappersCannotBeOpened() async {
        await #expect(throws: SourceError.self) { try await open(setupSource(.otherApp, bundleID: "")) }
    }
}
