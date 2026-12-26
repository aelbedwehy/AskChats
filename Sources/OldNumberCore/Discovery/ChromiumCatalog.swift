/// A Chromium browser and where it keeps its data.
public struct ChromiumBrowser: Hashable, Sendable {
    public let name: String
    public let bundleID: String
    /// Relative to `~/Library/Application Support`.
    public let dataFolder: String
    /// Where "Allow JavaScript from Apple Events" lives in this browser's menus.
    public let developerMenu: String

    init(_ name: String, _ bundleID: String, _ dataFolder: String, menu: String = "View > Developer") {
        self.name = name; self.bundleID = bundleID; self.dataFolder = dataFolder; developerMenu = menu
    }

    public var app: BrowserApp { BrowserApp(name: name, bundleID: bundleID, engine: .chromium) }

    private static let edgeMenu = "Tools > Developer"

    public static let known: [ChromiumBrowser] = [
        .init("Google Chrome", "com.google.Chrome", "Google/Chrome"),
        .init("Google Chrome Beta", "com.google.Chrome.beta", "Google/Chrome Beta"),
        .init("Google Chrome Dev", "com.google.Chrome.dev", "Google/Chrome Dev"),
        .init("Google Chrome Canary", "com.google.Chrome.canary", "Google/Chrome Canary"),
        .init("Chromium", "org.chromium.Chromium", "Chromium"),
        .init("Brave", "com.brave.Browser", "BraveSoftware/Brave-Browser"),
        .init("Brave Beta", "com.brave.Browser.beta", "BraveSoftware/Brave-Browser-Beta"),
        .init("Brave Nightly", "com.brave.Browser.nightly", "BraveSoftware/Brave-Browser-Nightly"),
        .init("Microsoft Edge", "com.microsoft.edgemac", "Microsoft Edge", menu: edgeMenu),
        .init("Microsoft Edge Beta", "com.microsoft.edgemac.Beta", "Microsoft Edge Beta", menu: edgeMenu),
        .init("Microsoft Edge Dev", "com.microsoft.edgemac.Dev", "Microsoft Edge Dev", menu: edgeMenu),
        .init("Microsoft Edge Canary", "com.microsoft.edgemac.Canary", "Microsoft Edge Canary", menu: edgeMenu),
        .init("Arc", "company.thebrowser.Browser", "Arc/User Data"),
        .init("Vivaldi", "com.vivaldi.Vivaldi", "Vivaldi"),
        .init("Opera", "com.operasoftware.Opera", "com.operasoftware.Opera"),
        .init("Opera GX", "com.operasoftware.OperaGX", "com.operasoftware.OperaGX"),
        .init("Opera Beta", "com.operasoftware.OperaNext", "com.operasoftware.OperaNext"),
        .init("Opera Developer", "com.operasoftware.OperaDeveloper", "com.operasoftware.OperaDeveloper"),
        .init("Yandex Browser", "ru.yandex.desktop.yandex-browser", "Yandex/YandexBrowser"),
    ]
}
