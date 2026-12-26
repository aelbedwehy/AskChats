import AppKit
import AskChatsCore

/// Puts the demo app into the state named by `--screen`, for screenshots and manual checks.
@MainActor
enum DemoScreens {
    static func show(_ options: LaunchOptions, in model: AppModel, router: WindowRouter) async {
        guard options.isDemo, model.summary(DemoNumbers.shop) != nil else { return }
        await model.select(.account(DemoNumbers.shop))
        if let chatID = options.chatID {
            await model.openChat(chatID)
        }
        switch options.screen {
        case .main, .empty, .nowhatsapp: break
        case .settings: router.openSettings()
        case .confirm: preview(.confirm, in: model)
        case .progress: preview(.running(.readingMessages(done: 4_800, total: 12_480)), in: model)
        case .result: preview(.finished(DemoBackupRunner.report(for: DemoNumbers.shop, source: "Google Chrome")), in: model)
        case .failure: preview(.failed(sampleFailure), in: model)
        case .search: search("أوردر", in: model)
        case .noresults: search("zebra crossing", in: model)
        case .source: await model.select(.source("com.google.Chrome/Profile 1"))
        case .hit: await showHit(model)
        }
    }

    private static var sampleFailure: FailureAdvice {
        FailureAdvice(SourceError.accountChanged(expected: DemoNumbers.shop, found: DemoNumbers.newLine))
    }

    private static func preview(_ stage: BackupStage, in model: AppModel) {
        guard let source = model.preferredSource(for: DemoNumbers.shop),
              let request = model.request(for: source) else { return }
        model.backup.preview(request, stage: stage)
    }

    private static func search(_ query: String, in model: AppModel) {
        model.search.scope = .allNumbers
        model.search.query = query
        model.search.isPresented = true
    }

    /// Opens a message from the middle of the long chat, as a search result would.
    private static func showHit(_ model: AppModel) async {
        let hits = try? await model.client.search("الفاتورة اتبعتت", account: DemoNumbers.shop, limit: 200)
        if let hits, !hits.isEmpty {
            await model.openHit(hits[hits.count / 2])
        }
    }
}
