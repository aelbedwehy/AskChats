import Foundation
import Testing
@testable import AskChatsCore

private let data = "Google/Chrome"
private let chrome = ChromiumBrowser.known[0]
private let off = #"{"browser":{"allow_javascript_apple_events":false},"n":9223372036854775807}"#
private let on = #"{"browser":{"allow_javascript_apple_events":true},"n":9223372036854775807}"#

/// A browser that quits when asked (or not), and may save its settings on the way out.
private actor FakeControl: BrowserControl {
    private(set) var running: Bool
    private let obeys: Bool
    private let onQuit: @Sendable () -> Void
    private(set) var events: [String] = []

    init(running: Bool = true, obeys: Bool = true, onQuit: @escaping @Sendable () -> Void = {}) {
        self.running = running; self.obeys = obeys; self.onQuit = onQuit
    }

    func isRunning(_ bundleID: String) async -> Bool { running }
    func askToQuit(_ bundleID: String) async {
        events.append("quit")
        if obeys { onQuit(); running = false }
    }
    func reopen(_ bundleID: String) async throws { events.append("reopen"); running = true }
    func pause(_ duration: Duration) async throws {}
}

private func home(_ preferences: String = off) throws -> (Scratch, URL) {
    let scratch = try Scratch()
    let file = try scratch.write(preferences, to: "\(data)/Default/Preferences")
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    return (scratch, file)
}

private func setup(_ scratch: Scratch, _ control: FakeControl, at seconds: Double = 0) -> ChromiumSetup {
    ChromiumSetup(
        applicationSupport: scratch.url, control: control, quitLimit: .seconds(2),
        now: { Date(timeIntervalSinceReferenceDate: 800_000_000 + seconds) })
}

private func text(_ file: URL) throws -> String { try String(contentsOf: file, encoding: .utf8) }

private func copies(beside file: URL) throws -> [URL] {
    try FileManager.default.contentsOfDirectory(at: file.deletingLastPathComponent(), includingPropertiesForKeys: nil)
        .filter { $0.lastPathComponent.hasPrefix("Preferences.before-askchats-") }
}

private func mode(_ file: URL) throws -> Int? {
    try (FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? NSNumber)?.intValue
}

@Suite struct SetupChromiumTests {
    @Test func quitsChangesKeepsACopyAndReopens() async throws {
        let (scratch, file) = try home()
        let control = FakeControl()
        let result = try await setup(scratch, control).turnOn(chrome, profiles: ["Default"])
        #expect(result == ChromiumSetupResult(changedProfiles: ["Default"], restarted: true))
        #expect(await control.events == ["quit", "reopen"])
        #expect(try text(file) == on)
        #expect(try mode(file) == 0o600)
        let copy = try #require(try copies(beside: file).first)
        #expect(try text(copy) == off)
        #expect(try mode(copy) == 0o600)
        #expect(copy.lastPathComponent.wholeMatch(of: #/Preferences\.before-askchats-\d{8}-\d{6}/#) != nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: file.deletingLastPathComponent().path).count == 2)
    }

    @Test func readsTheFileAgainAfterTheBrowserSavedItOnQuitting() async throws {
        let (scratch, file) = try home()
        let late = #"{"browser":{"allow_javascript_apple_events":false},"late":1}"#
        let control = FakeControl(onQuit: { try? Data(late.utf8).write(to: file) })
        try await setup(scratch, control).turnOn(chrome, profiles: ["Default"])
        #expect(try text(file) == #"{"browser":{"allow_javascript_apple_events":true},"late":1}"#)
    }

    @Test func aBrowserThatStaysOpenIsNeverForced() async throws {
        let (scratch, file) = try home()
        let control = FakeControl(obeys: false)
        await #expect(throws: ChromiumSetupError.stillRunning(browser: "Google Chrome")) {
            try await setup(scratch, control).turnOn(chrome, profiles: ["Default"])
        }
        #expect(await control.events == ["quit"])
        #expect(try text(file) == off)
        #expect(try copies(beside: file).isEmpty)
    }

    @Test func aBrowserThatIsAlreadySetIsLeftAlone() async throws {
        let (scratch, _) = try home(on)
        let control = FakeControl()
        let result = try await setup(scratch, control).turnOn(chrome, profiles: ["Default"])
        #expect(result == ChromiumSetupResult(changedProfiles: [], restarted: false))
        #expect(await control.events.isEmpty)
    }

    @Test func turningOffReplacesTheEarlierCopy() async throws {
        let (scratch, file) = try home()
        let control = FakeControl(running: false)
        try await setup(scratch, control).turnOn(chrome, profiles: ["Default"])
        let result = try await setup(scratch, control, at: 60).turnOff(chrome, profiles: ["Default"])
        #expect(result == ChromiumSetupResult(changedProfiles: ["Default"], restarted: false))
        #expect(try text(file) == off)
        #expect(try copies(beside: file).map(text) == [on])
        #expect(await control.events.isEmpty)
    }

    @Test func changesEveryProfileWithOneRestart() async throws {
        let (scratch, file) = try home()
        let second = try scratch.write(off, to: "\(data)/Profile 2/Preferences")
        let control = FakeControl()
        let result = try await setup(scratch, control).turnOn(chrome, profiles: ["Default", "Profile 2"])
        #expect(result.changedProfiles == ["Default", "Profile 2"])
        #expect(await control.events == ["quit", "reopen"])
        #expect(try text(file) == on && text(second) == on)
    }

    @Test func refusesWithoutTouchingTheBrowser() async throws {
        let (scratch, _) = try home("not settings")
        let control = FakeControl()
        await #expect(throws: ChromiumSetupError.settingsUnreadable(browser: "Google Chrome")) {
            try await setup(scratch, control).turnOn(chrome, profiles: ["Default"])
        }
        await #expect(throws: ChromiumSetupError.profileNotFound(browser: "Google Chrome")) {
            try await setup(scratch, control).turnOn(chrome, profiles: ["../Default"])
        }
        #expect(await control.events.isEmpty)
    }
}
