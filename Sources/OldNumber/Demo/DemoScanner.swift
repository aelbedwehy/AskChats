import OldNumberCore

struct DemoScanner: SourceScanner {
    var findsNothing = false

    func scan() async -> [DetectedSource] {
        findsNothing ? [] : Self.sources
    }

    static let sources: [DetectedSource] = [
        DetectedSource(
            id: "com.google.Chrome/Default", kind: .chromiumBrowser, appName: "Google Chrome",
            bundleID: "com.google.Chrome", profileID: "Default", profileName: "Shop",
            account: DemoNumbers.shop, readiness: .ready),
        DetectedSource(
            id: "com.google.Chrome/Profile 1", kind: .chromiumBrowser, appName: "Google Chrome",
            bundleID: "com.google.Chrome", profileID: "Profile 1", profileName: "Warehouse",
            account: DemoNumbers.warehouse,
            readiness: .needsSetting(
                "In Chrome, choose View > Developer > Allow JavaScript from Apple Events. Then press Check Again.")),
        DetectedSource(
            id: "net.whatsapp.WhatsApp", kind: .whatsAppMacApp, appName: "WhatsApp",
            bundleID: "net.whatsapp.WhatsApp", account: DemoNumbers.warehouse, readiness: .ready),
        DetectedSource(
            id: "com.brave.Browser/Default", kind: .chromiumBrowser, appName: "Brave",
            bundleID: "com.brave.Browser", profileID: "Default", account: DemoNumbers.newLine, readiness: .ready),
        DetectedSource(
            id: "com.apple.Safari", kind: .safari, appName: "Safari", bundleID: "com.apple.Safari",
            readiness: .needsWhatsAppTab),
        DetectedSource(
            id: "org.mozilla.firefox", kind: .firefox, appName: "Firefox", bundleID: "org.mozilla.firefox",
            readiness: .notSupportedYet("Firefox cannot be backed up yet. Sign in with Chrome or Safari instead.")),
    ]
}
