import AskChatsCore

/// The one thing to do next about a place, so that there is never more than one button to press.
enum NextStep: Equatable {
    case sync(AccountID)
    case setUpChromium
    case setUpFirefox
    case openWhatsApp
    case openFullDiskAccess
    /// macOS has to be told that AskChats may control this browser.
    case allowControl
    /// Only the user can change what is wrong; the text says how.
    case checkAgain

    /// Whether something must be set up before a sync can work.
    var isSetup: Bool {
        switch self {
        case .sync, .checkAgain: false
        case .setUpChromium, .setUpFirefox, .openWhatsApp, .openFullDiskAccess, .allowControl: true
        }
    }

    /// `appleEvents` is the Chromium setting of this profile; `firefox` matters only for Firefox.
    static func of(_ place: Place, appleEvents: Bool, firefox: Machine.FirefoxState, isRunning: Bool) -> NextStep {
        let source = place.source
        switch source.kind {
        case .otherApp:
            return .checkAgain
        case .whatsAppMacApp:
            if case .needsPermission = source.readiness { return .openFullDiskAccess }
            if case .notSupportedYet = source.readiness { return .checkAgain }
            return source.account.map(NextStep.sync) ?? .checkAgain
        case .chromiumBrowser, .safari, .firefox:
            break
        }
        if case .needsPermission = source.readiness { return .allowControl }
        guard let account = source.account else {
            // A Safari tab that cannot be read needs its setting, not another tab.
            if source.kind == .safari, case .needsSetting = source.readiness { return .checkAgain }
            return .openWhatsApp
        }
        if source.kind == .chromiumBrowser, !appleEvents { return .setUpChromium }
        // A closed Firefox with the helper in place may well have the add-on: a sync opens it and finds out.
        // One whose add-on has called in before only has to be waited for.
        if source.kind == .firefox, !firefox.connected,
           !firefox.helperInstalled || isRunning && source.readiness != .needsConnection { return .setUpFirefox }
        switch source.readiness {
        case .needsSetting where source.kind == .safari: return .checkAgain
        case .notSupportedYet: return .checkAgain
        default: return .sync(account)
        }
    }
}
