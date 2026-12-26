import AppKit
import AskChatsCore

/// Keeps the numbers the user made automatic up to date: when the app opens, then every few hours, and after sleep.
@MainActor
final class AutoSync {
    static let every: TimeInterval = 3 * 60 * 60
    /// Opening the app twice in a row does not sync twice.
    private static let onLaunch: TimeInterval = 10 * 60
    private static let check: TimeInterval = 10 * 60

    private let model: AppModel
    private var timer: Timer?

    init(model: AppModel) { self.model = model }

    func start() {
        guard timer == nil, !model.environment.isDemo else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.check, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick(every: Self.every) }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.tick(every: Self.every) } }
        tick(every: Self.onLaunch)
    }

    private func tick(every: TimeInterval) {
        Task {
            await model.environment.upkeep()
            // Looking around asks browsers questions, so it is done only when some number is automatic.
            guard model.accounts.contains(where: { $0.mode == .automatic }) else { return }
            await model.sync.sync(nil, trigger: .timer(now: .now, every: every))
        }
    }
}
