/// Counts the jobs that a relaunch would cut off. Anything long that the app runs goes through here.
@MainActor
final class WorkTracker {
    private var running = 0
    var isBusy: Bool { running > 0 }

    func begin() { running += 1 }
    func end() { running = max(0, running - 1) }

    /// An export or import that counts as work from start to end, also when it fails.
    func tracking(_ transfer: @escaping AppEnvironment.Transfer) -> AppEnvironment.Transfer {
        { url in
            await self.begin()
            do {
                try await transfer(url)
            } catch {
                await self.end()
                throw error
            }
            await self.end()
        }
    }
}
