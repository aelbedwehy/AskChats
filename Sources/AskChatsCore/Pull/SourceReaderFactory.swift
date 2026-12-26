/// The reader that backs up a detected source.
public enum SourceReaderFactory {
    public static func reader(for source: DetectedSource) throws -> any SourceReader {
        try reader(for: source, firefox: .shared)
    }

    /// `firefox` holds the extensions the app is connected to.
    public static func reader(for source: DetectedSource, firefox: FirefoxBridge) throws -> any SourceReader {
        switch source.kind {
        case .chromiumBrowser, .safari:
            guard let browser = BrowserApp.known(bundleID: source.bundleID) else {
                throw SourceError.notReady(.notSupportedYet("AskChats does not know how to read \(source.appName)."))
            }
            return WebTabReader(browser: browser, expected: source.account, runner: OSAScriptRunner())
        case .whatsAppMacApp:
            guard let file = source.dataLocation else {
                throw SourceError.unexpectedData("the WhatsApp database is not there")
            }
            return MacAppReader(database: file)
        case .firefox:
            if case .notSupportedYet = source.readiness { throw SourceError.notReady(source.readiness) }
            return WebTabReader(firefox: firefox, expected: source.account)
        case .otherApp:
            if case .notSupportedYet = source.readiness { throw SourceError.notReady(source.readiness) }
            throw SourceError.notReady(.notSupportedYet("AskChats cannot back up \(source.appName) yet."))
        }
    }
}
