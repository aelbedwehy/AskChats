import AppKit

extension Updater {
    /// The updater of this copy of the app. `isBusy` answers whether a sync, import or export runs.
    static func live(isDemo: Bool, bundle: Bundle = .main, isBusy: @escaping @MainActor () -> Bool) -> Updater {
        let block = UpdateBlock.reason(for: .init(bundle), isDemo: isDemo && !UpdateTest.isActive(bundle))
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return Updater(
            version: version ?? Strings.Update.developmentBuild, block: block,
            engine: block == nil ? SparkleEngine(bundle: bundle) : nil,
            isBusy: { isBusy() || isAskingSomething })
    }

    /// An open sheet or panel also waits: relaunching would throw the user's answer away,
    /// and macOS does not let an app quit under one.
    private static var isAskingSomething: Bool {
        NSApp.modalWindow != nil || NSApp.windows.contains { $0.attachedSheet != nil }
    }
}
