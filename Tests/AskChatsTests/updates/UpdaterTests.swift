import Foundation
import Sparkle
import Testing
@testable import AskChats

@MainActor
private final class UpdateEngineFake: UpdateEngine {
    weak var events: Updater?
    var checksAutomatically = true
    var lastCheck: Date?
    var startError: (any Error)?
    private(set) var quietChecks = 0
    private(set) var shownChecks = 0

    func start() throws {
        if let startError { throw startError }
    }

    func checkQuietly() { quietChecks += 1 }
    func checkAndShow() { shownChecks += 1 }
}

@MainActor
private final class UpdateBusyFlag {
    var isBusy = false
    private(set) var installs = 0
    func install() { installs += 1 }
}

private struct UpdateTestError: Error {}

@MainActor
private func makeUpdater(
    _ engine: UpdateEngineFake?, busy: UpdateBusyFlag = UpdateBusyFlag(), block: UpdateBlock? = nil
) -> Updater {
    Updater(
        version: "1.0.0", block: block, engine: engine, isBusy: { busy.isBusy },
        pause: { try await Task.sleep(for: .milliseconds(1)) })
}

@MainActor
struct UpdaterTests {
    @Test func everyLaunchChecksAtOnceWhenAutomatic() {
        let engine = UpdateEngineFake()
        engine.lastCheck = Date(timeIntervalSince1970: 100)
        let updater = makeUpdater(engine)
        updater.start()
        #expect(engine.quietChecks == 1)
        #expect(engine.shownChecks == 0)
        #expect(updater.isAutomatic)
        #expect(updater.lastCheck == engine.lastCheck)
    }

    @Test func switchedOffItDoesNotCheckByItselfButStillOnRequest() {
        let engine = UpdateEngineFake()
        engine.checksAutomatically = false
        let updater = makeUpdater(engine)
        updater.start()
        #expect(engine.quietChecks == 0)
        updater.checkNow()
        #expect(engine.shownChecks == 1)
        updater.setAutomatic(true)
        #expect(engine.checksAutomatically && updater.isAutomatic)
    }

    @Test func aBlockedCopyNeverTouchesTheEngine() {
        let engine = UpdateEngineFake()
        let updater = makeUpdater(engine, block: .demo)
        updater.start()
        updater.checkNow()
        updater.setAutomatic(false)
        #expect(engine.events == nil)
        #expect(engine.quietChecks == 0 && engine.shownChecks == 0 && engine.checksAutomatically)
        #expect(updater.state == .off(.demo))
        #expect(updater.isOff && !updater.canCheck)
    }

    @Test func aStartThatFailsStaysQuiet() {
        let engine = UpdateEngineFake()
        engine.startError = UpdateTestError()
        let updater = makeUpdater(engine)
        updater.start()
        updater.checkNow()
        #expect(updater.state == .failed)
        #expect(engine.quietChecks == 0 && engine.shownChecks == 0)
    }

    @Test func aDownloadedUpdateWaitsForTheWorkToEnd() async {
        let busy = UpdateBusyFlag()
        busy.isBusy = true
        let updater = makeUpdater(UpdateEngineFake(), busy: busy)
        updater.start()
        updater.didFind(version: "1.1.0")
        updater.readyToInstall(version: "1.1.0") { busy.install() }
        updater.cycleFinished(failed: false)
        try? await Task.sleep(for: .milliseconds(20))
        #expect(busy.installs == 0)
        #expect(updater.state == .waiting("1.1.0"))
        #expect(!updater.canCheck)

        busy.isBusy = false
        await updater.gate.task?.value
        #expect(busy.installs == 1)
        #expect(updater.state == .installing("1.1.0"))
    }

    @Test func installingNeverHappensInsideSparklesOwnCall() async {
        let busy = UpdateBusyFlag()
        let updater = makeUpdater(UpdateEngineFake(), busy: busy)
        updater.readyToInstall(version: "1.1.0") { busy.install() }
        #expect(busy.installs == 0)
        await updater.gate.task?.value
        #expect(busy.installs == 1)
    }

    @Test func aRelaunchIsPostponedOnlyWhileBusy() async {
        let busy = UpdateBusyFlag()
        let updater = makeUpdater(UpdateEngineFake(), busy: busy)
        #expect(!updater.postponeIfBusy(version: "1.1.0") { busy.install() })
        #expect(updater.state == .installing("1.1.0"))

        busy.isBusy = true
        #expect(updater.postponeIfBusy(version: "1.1.0") { busy.install() })
        #expect(busy.installs == 0)
        busy.isBusy = false
        await updater.gate.task?.value
        #expect(busy.installs == 1)
    }

    @Test func theEndOfACheckSettlesTheState() {
        let engine = UpdateEngineFake()
        let updater = makeUpdater(engine)
        updater.start()

        updater.didStartCheck()
        updater.didFindNothing()
        engine.lastCheck = Date(timeIntervalSince1970: 500)
        updater.cycleFinished(failed: false)
        #expect(updater.state == .upToDate)
        #expect(updater.lastCheck == Date(timeIntervalSince1970: 500))

        updater.didStartCheck()
        updater.cycleFinished(failed: true)
        #expect(updater.state == .failed)
        #expect(updater.canCheck)

        updater.didStartCheck()
        updater.didFind(version: "2.0.0")
        updater.cycleFinished(failed: false)
        #expect(updater.state == .idle)
    }

    @Test func nothingNewerAndLaterAreNotFailures() {
        func sparkle(_ code: SUError) -> NSError {
            NSError(domain: SUSparkleErrorDomain, code: Int(code.rawValue))
        }
        #expect(!SparkleEngine.isFailure(sparkle(.noUpdateError)))
        #expect(!SparkleEngine.isFailure(sparkle(.installationCanceledError)))
        #expect(SparkleEngine.isFailure(sparkle(.downloadError)))
        #expect(SparkleEngine.isFailure(sparkle(.signatureError)))
        #expect(SparkleEngine.isFailure(URLError(.notConnectedToInternet)))
    }
}

@MainActor
struct UpdateWorkTests {
    @Test func workIsCountedWhileItRunsAndAfterAFailure() async throws {
        let work = WorkTracker()
        let url = URL(filePath: "/tmp/unused")
        let running = work.tracking { _ in
            let busy = await work.isBusy
            #expect(busy)
        }
        try await running(url)
        #expect(!work.isBusy)

        let failing = work.tracking { _ in throw UpdateTestError() }
        await #expect(throws: UpdateTestError.self) { try await failing(url) }
        #expect(!work.isBusy)

        work.begin()
        work.begin()
        work.end()
        #expect(work.isBusy)
        work.end()
        work.end()
        #expect(!work.isBusy)
    }

    @Test func aNewerInstallReplacesTheWaitingOne() async {
        let flag = UpdateBusyFlag()
        flag.isBusy = true
        let gate = InstallGate(isBusy: { flag.isBusy }, pause: { try await Task.sleep(for: .milliseconds(1)) })
        var ran: [Int] = []
        gate.whenIdle { ran.append(1) }
        let first = gate.task
        gate.whenIdle { ran.append(2) }
        flag.isBusy = false
        await first?.value
        await gate.task?.value
        #expect(ran == [2])
    }
}

struct UpdateBlockTests {
    private func copy(
        path: String = "/Applications/AskChats.app", identifier: String? = "com.elbedwehy.askchats",
        feed: String? = "https://example.invalid/appcast.xml", key: String? = "key", readOnly: Bool = false
    ) -> UpdateBlock.Copy {
        UpdateBlock.Copy(
            bundle: URL(filePath: path), identifier: identifier, feed: feed, publicKey: key,
            isReadOnlyVolume: readOnly)
    }

    @Test func anInstalledCopyUpdates() {
        #expect(UpdateBlock.reason(for: copy(), isDemo: false) == nil)
    }

    @Test func demoModeNeverUpdates() {
        #expect(UpdateBlock.reason(for: copy(), isDemo: true) == .demo)
    }

    @Test func aBareBinaryIsNotAnApp() {
        #expect(UpdateBlock.reason(for: copy(identifier: nil), isDemo: false) == .notAnApp)
        #expect(UpdateBlock.reason(for: copy(path: "/tmp/.build/debug"), isDemo: false) == .notAnApp)
    }

    @Test func aDiskImageOrTranslocatedCopyAsksToBeMoved() {
        let image = copy(path: "/Volumes/AskChats 1.0.0/AskChats.app", readOnly: true)
        #expect(UpdateBlock.reason(for: image, isDemo: false) == .wrongPlace)
        let moved = copy(path: "/private/var/folders/aa/T/AppTranslocation/1234/d/AskChats.app")
        #expect(UpdateBlock.reason(for: moved, isDemo: false) == .wrongPlace)
    }

    @Test func aBuildWithoutAKeyDoesNotUpdate() {
        #expect(UpdateBlock.reason(for: copy(key: nil), isDemo: false) == .notConfigured)
        #expect(UpdateBlock.reason(for: copy(feed: ""), isDemo: false) == .notConfigured)
    }

    @Test func theReleasedAppNeverHonoursTheTestMark() {
        #expect(!UpdateTest.isActive(identifier: UpdateTest.releasedIdentifier, mark: true))
        #expect(UpdateTest.isActive(identifier: "com.elbedwehy.askchats.updatetest.1", mark: true))
        #expect(!UpdateTest.isActive(identifier: "com.elbedwehy.askchats.updatetest.1", mark: nil))
    }
}
