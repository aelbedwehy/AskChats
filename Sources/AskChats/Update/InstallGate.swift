/// Holds back a relaunch until nothing is running. If the app quits first, Sparkle installs then anyway.
@MainActor
final class InstallGate {
    typealias Pause = @Sendable () async throws -> Void

    private let isBusy: @MainActor () -> Bool
    private let pause: Pause
    private(set) var task: Task<Void, Never>?

    init(isBusy: @escaping @MainActor () -> Bool, pause: @escaping Pause = { try await Task.sleep(for: .seconds(5)) }) {
        self.isBusy = isBusy
        self.pause = pause
    }

    var isBusyNow: Bool { isBusy() }

    /// Runs `action` once the app is idle. Always later, never inside the call: Sparkle is still
    /// in its own callback when it hands over the block. A newer action replaces a waiting one.
    func whenIdle(_ action: @escaping @MainActor () -> Void) {
        task?.cancel()
        task = Task { [isBusy, pause] in
            do {
                while isBusy() { try await pause() }
                try Task.checkCancellation()
            } catch {
                return
            }
            action()
        }
    }
}
