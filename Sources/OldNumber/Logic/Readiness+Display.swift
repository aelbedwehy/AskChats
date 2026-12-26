import OldNumberCore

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
            title = Strings.Source.readyTitle
            symbol = "checkmark.circle.fill"
            instructions = Strings.Source.readyHelp
        case .needsAppOpen:
            title = Strings.Source.appClosedTitle(appName)
            symbol = "power.circle"
            instructions = Strings.Source.appClosedHelp(appName)
        case .needsWhatsAppTab:
            title = Strings.Source.noTabTitle
            symbol = "macwindow.badge.plus"
            instructions = Strings.Source.noTabHelp(appName)
        case .needsSetting(let text):
            title = Strings.Source.settingTitle
            symbol = "gearshape.circle"
            instructions = text
        case .needsPermission(let text):
            title = Strings.Source.permissionTitle
            symbol = "lock.circle"
            instructions = text
        case .notSupportedYet(let text):
            title = Strings.Source.unsupportedTitle
            symbol = "minus.circle"
            instructions = text
        }
    }
}
