import AppKit
import Sparkle

/// Sparkle, driven by `Updater`. The keys it reads are written into Info.plist by `scripts/build-app.sh`.
@MainActor
final class SparkleEngine: NSObject, UpdateEngine, SPUUpdaterDelegate {
    weak var events: Updater?
    private let bundle: Bundle
    private lazy var updater = SPUUpdater(
        hostBundle: bundle, applicationBundle: bundle,
        userDriver: SPUStandardUserDriver(hostBundle: bundle, delegate: nil), delegate: self)

    init(bundle: Bundle) {
        self.bundle = bundle
        super.init()
    }

    var checksAutomatically: Bool {
        get { updater.automaticallyChecksForUpdates }
        set { updater.automaticallyChecksForUpdates = newValue }
    }

    var lastCheck: Date? { updater.lastUpdateCheckDate }

    func start() throws {
        _ = updater.clearFeedURLFromUserDefaults()
        try updater.start()
    }

    func checkQuietly() {
        updater.checkForUpdatesInBackground()
    }

    func checkAndShow() {
        NSApp.activate()
        updater.checkForUpdates()
    }

    // MARK: SPUUpdaterDelegate

    /// Always the signed address. Without this, a user default or launch argument could redirect the feed.
    func feedURLString(for updater: SPUUpdater) -> String? {
        bundle.object(forInfoDictionaryKey: "SUFeedURL") as? String
    }

    func allowedSystemProfileKeys(for updater: SPUUpdater) -> [String]? { [] }

    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        events?.didStartCheck()
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        events?.didFind(version: item.displayVersionString)
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) {
        events?.didFindNothing()
    }

    /// An update was downloaded quietly. Instead of waiting for a quit, install as soon as the app is idle.
    func updater(
        _ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
    ) -> Bool {
        guard let events else { return false }
        events.readyToInstall(version: item.displayVersionString, install: Self.onMain(immediateInstallHandler))
        return true
    }

    func updater(
        _ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
        untilInvokingBlock installHandler: @escaping () -> Void
    ) -> Bool {
        events?.postponeIfBusy(version: item.displayVersionString, relaunch: Self.onMain(installHandler)) ?? false
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
        events?.cycleFinished(failed: error.map(Self.isFailure) ?? false)
    }

    /// Sparkle hands its blocks over on the main thread and expects them back there; they only lack the mark.
    private static func onMain(_ block: @escaping () -> Void) -> @MainActor () -> Void {
        nonisolated(unsafe) let block = block
        return { block() }
    }

    /// "Nothing newer" and "the user said later" are ordinary ends of a check, not failures.
    static func isFailure(_ error: any Error) -> Bool {
        let error = error as NSError
        guard error.domain == SUSparkleErrorDomain else { return true }
        let ordinary: [SUError] = [.noUpdateError, .installationCanceledError, .installationAuthorizeLaterError]
        return !ordinary.contains { Int($0.rawValue) == error.code }
    }
}
