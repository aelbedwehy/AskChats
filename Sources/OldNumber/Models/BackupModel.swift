import Foundation
import OldNumberCore
import Observation

/// What the confirmation sheet asks about.
struct BackupRequest: Identifiable, Equatable {
    var source: DetectedSource
    var account: AccountID
    var label: String?
    var lastBackupAt: Date?
    var id: String { source.id }
}

enum BackupStage: Equatable {
    case confirm
    case running(BackupProgress?)
    case finished(MergeResult)
    case failed(FailureAdvice)

    var isRunning: Bool {
        if case .running = self { true } else { false }
    }
}

@MainActor @Observable
final class BackupModel {
    var request: BackupRequest?
    private(set) var stage = BackupStage.confirm
    @ObservationIgnored var onFinish: () async -> Void = {}

    private let runner: any BackupRunning
    private var task: Task<Void, Never>?

    init(runner: any BackupRunning) {
        self.runner = runner
    }

    /// Shows the confirmation. A running backup stays in front.
    func ask(_ new: BackupRequest) {
        guard !stage.isRunning else { return }
        stage = .confirm
        request = new
    }

    /// Starts the backup the user just confirmed. The approval comes from the confirm button only.
    func start(approval: BackupApproval) {
        guard stage == .confirm, let request, approval.account == request.account else { return }
        stage = .running(nil)
        let runner = runner
        task = Task {
            do {
                let result = try await runner.run(source: request.source, approval: approval) { [weak self] progress in
                    await self?.update(progress)
                }
                stage = .finished(result)
            } catch {
                stage = .failed(FailureAdvice(Task.isCancelled ? CancellationError() : error))
            }
            await onFinish()
        }
    }

    func stop() {
        task?.cancel()
    }

    func close() {
        guard !stage.isRunning else { return }
        request = nil
    }

    /// Shows a sheet state for screenshots. Runs nothing and creates no approval.
    func preview(_ request: BackupRequest, stage: BackupStage) {
        self.stage = stage
        self.request = request
    }

    private func update(_ progress: BackupProgress) {
        if stage.isRunning { stage = .running(progress) }
    }
}
