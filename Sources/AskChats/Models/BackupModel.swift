import Foundation
import AskChatsCore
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
    case running(SyncStep?)
    case finished(SyncReport)
    case failed(FailureAdvice)

    var isRunning: Bool {
        if case .running = self { true } else { false }
    }
}

@MainActor @Observable
final class BackupModel {
    var request: BackupRequest?
    private(set) var stage = BackupStage.confirm

    private let sync: SyncCenter
    private var task: Task<Void, Never>?

    init(sync: SyncCenter) {
        self.sync = sync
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
        task = Task {
            do {
                stage = .finished(try await sync.run(
                    request.source, account: approval.account,
                    approve: { BackupApproval(userApproved: approval.account) },
                    onStep: { [weak self] step in self?.update(step) }))
            } catch {
                stage = .failed(FailureAdvice(Task.isCancelled ? CancellationError() : error))
            }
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

    private func update(_ step: SyncStep) {
        if stage.isRunning { stage = .running(step) }
    }
}
