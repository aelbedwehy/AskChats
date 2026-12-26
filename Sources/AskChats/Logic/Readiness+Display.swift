import AskChatsCore

/// Plain words for what a detected WhatsApp still needs.
struct ReadinessInfo: Equatable {
    var title: String
    var symbol: String
    var instructions: String
    var isReady: Bool

    init(_ readiness: Readiness, appName: String) {
        isReady = readiness == .ready
        switch readiness {
        case .ready:
            title = Strings.Setup.ready
            symbol = "checkmark.circle.fill"
            instructions = Strings.Readiness.readyHelp
        case .needsAppOpen:
            title = Strings.Readiness.appClosedTitle(appName)
            symbol = "power.circle"
            instructions = Strings.Readiness.appClosedHelp(appName)
        case .needsWhatsAppTab:
            title = Strings.Readiness.noTabTitle
            symbol = "macwindow.badge.plus"
            instructions = Strings.Readiness.noTabHelp(appName)
        case .needsConnection:
            title = Strings.Readiness.connectingTitle
            symbol = "arrow.triangle.2.circlepath"
            instructions = Strings.Readiness.connectingHelp
        case .needsSetting(let text):
            title = Strings.Readiness.settingTitle
            symbol = "gearshape.circle"
            instructions = text
        case .needsPermission(let text):
            title = Strings.Readiness.permissionTitle
            symbol = "lock.circle"
            instructions = text
        case .notSupportedYet(let text):
            title = Strings.Readiness.unsupportedTitle
            symbol = "minus.circle"
            instructions = text
        }
    }
}
