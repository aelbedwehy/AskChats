import Foundation
import Observation

/// What the Settings section and the menu show.
enum UpdateState: Equatable, Sendable {
    case off(UpdateBlock)
    case idle
    case checking
    case upToDate
    case downloading(String)
    /// Downloaded, and held until the running work ends.
    case waiting(String)
    case installing(String)
    case failed
}

/// The part of Sparkle the app drives.
@MainActor
protocol UpdateEngine: AnyObject {
    var events: Updater? { get set }
    var checksAutomatically: Bool { get set }
    var lastCheck: Date? { get }
    func start() throws
    /// A check that shows nothing unless there is an update.
    func checkQuietly()
    /// A check the user asked for, with Sparkle's own windows.
    func checkAndShow()
}

/// Brings the app to the newest released version, and never in the middle of the user's work.
@MainActor @Observable
final class Updater {
    private(set) var state: UpdateState
    private(set) var lastCheck: Date?
    private(set) var isAutomatic = false
    let version: String

    @ObservationIgnored private var engine: (any UpdateEngine)?
    @ObservationIgnored let gate: InstallGate

    /// Without an engine, or with a `block`, nothing is ever checked.
    init(
        version: String, block: UpdateBlock?, engine: (any UpdateEngine)?,
        isBusy: @escaping @MainActor () -> Bool,
        pause: @escaping InstallGate.Pause = { try await Task.sleep(for: .seconds(5)) }
    ) {
        self.version = version
        self.engine = block == nil ? engine : nil
        gate = InstallGate(isBusy: isBusy, pause: pause)
        state = block.map(UpdateState.off) ?? .idle
    }

    var isOff: Bool {
        if case .off = state { true } else { false }
    }

    var canCheck: Bool {
        switch state {
        case .off, .checking, .downloading, .waiting, .installing: false
        case .idle, .upToDate, .failed: true
        }
    }

    /// Checks at once on every launch. A failure here only shows in Settings.
    func start() {
        guard let engine else { return }
        engine.events = self
        do {
            try engine.start()
        } catch {
            self.engine = nil
            state = .failed
            return
        }
        isAutomatic = engine.checksAutomatically
        lastCheck = engine.lastCheck
        if isAutomatic { engine.checkQuietly() }
    }

    func checkNow() {
        guard canCheck else { return }
        engine?.checkAndShow()
    }

    func setAutomatic(_ on: Bool) {
        guard let engine else { return }
        engine.checksAutomatically = on
        isAutomatic = on
    }

    // MARK: What the engine reports

    func didStartCheck() {
        state = .checking
    }

    func didFind(version: String) {
        state = .downloading(version)
    }

    func didFindNothing() {
        state = .upToDate
    }

    /// A downloaded update that needs only a relaunch.
    func readyToInstall(version: String, install: @escaping @MainActor () -> Void) {
        state = .waiting(version)
        gate.whenIdle { [weak self] in
            self?.state = .installing(version)
            install()
        }
    }

    /// Sparkle is about to relaunch, for example after the user pressed its button. `true` means "not yet".
    func postponeIfBusy(version: String, relaunch: @escaping @MainActor () -> Void) -> Bool {
        guard gate.isBusyNow else {
            state = .installing(version)
            return false
        }
        readyToInstall(version: version, install: relaunch)
        return true
    }

    /// The end of one check. `failed` covers no network, a bad feed or a bad signature.
    func cycleFinished(failed: Bool) {
        lastCheck = engine?.lastCheck ?? lastCheck
        if failed {
            state = .failed
        } else {
            switch state {
            case .checking, .downloading, .installing: state = .idle
            case .off, .idle, .upToDate, .waiting, .failed: break
            }
        }
    }
}
