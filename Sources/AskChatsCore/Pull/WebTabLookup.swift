import Foundation

/// Discovery's view of a browser's WhatsApp tabs. Never prompts.
public struct WebTabLookup: WhatsAppTabLookup {
    private let runner: any AppleScriptRunner
    private let permission: @Sendable (String) -> AutomationPermission.Status

    public init(
        runner: any AppleScriptRunner = OSAScriptRunner(),
        permission: @escaping @Sendable (String) -> AutomationPermission.Status = {
            AutomationPermission.status(bundleID: $0)
        }
    ) {
        self.runner = runner
        self.permission = permission
    }

    public func whatsAppTabs(in browser: BrowserApp) async -> TabLookup {
        switch permission(browser.bundleID) {
        case .denied: return .denied
        case .notAsked, .unavailable: return .unknown
        case .granted: break
        }
        let tabs = BrowserTabs(browser: browser, runner: runner)
        do {
            var found: [WhatsAppTab] = []
            for id in try await tabs.whatsAppTabIDs() {
                // The number needs JavaScript from Apple Events; the tab is there either way.
                found.append(WhatsAppTab(id: id, number: (try? await tabs.number(inTab: id)) ?? nil))
            }
            return .tabs(found)
        } catch SourceError.notReady(.needsPermission) {
            return .denied
        } catch {
            return .unknown
        }
    }
}

extension ScanEnvironment {
    /// This Mac as it is.
    public static func live() -> ScanEnvironment {
        ScanEnvironment(
            home: FileManager.default.homeDirectoryForCurrentUser, isRunning: runningApplicationCheck,
            tabs: WebTabLookup())
    }
}
