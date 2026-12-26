/// The reader that backs up a detected source.
public enum SourceReaderFactory {
    public static func reader(for source: DetectedSource) throws -> any SourceReader {
        switch source.kind {
        case .chromiumBrowser, .safari:
            guard let browser = BrowserApp.known(bundleID: source.bundleID) else {
                throw SourceError.notReady(.notSupportedYet("OldNumber does not know how to read \(source.appName)."))
            }
            return WebTabReader(browser: browser, expected: source.account, runner: OSAScriptRunner())
        case .whatsAppMacApp:
            guard let file = source.dataLocation else {
                throw SourceError.unexpectedData("the WhatsApp database is not there")
            }
            return MacAppReader(database: file)
        case .firefox, .otherApp:
            if case .notSupportedYet = source.readiness { throw SourceError.notReady(source.readiness) }
            throw SourceError.notReady(.notSupportedYet("OldNumber cannot back up \(source.appName) yet."))
        }
    }
}
