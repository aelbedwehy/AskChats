/// The AppleScript used to drive a browser. The only text built into a script is the browser's
/// bundle ID, which comes from the catalog; tab IDs and JavaScript are passed as arguments.
enum BrowserScripts {
    static let tabAddressPrefix = "https://web.whatsapp.com/"
    static let notRunning = "ONR_NOT_RUNNING"
    static let noTab = "ONR_NO_TAB"

    /// `listTabs` returns one tab ID per line.
    static let listHandler = "onrlisttabs"
    static let evaluateHandler = "onrevaluate"
    static let navigateHandler = "onrnavigate"

    static func listTabs(_ browser: BrowserApp) -> String {
        switch browser.engine {
        case .chromium: handler("\(listHandler)()", browser, chromiumList)
        case .safari: handler("\(listHandler)()", browser, safariList)
        }
    }

    static func evaluate(_ browser: BrowserApp) -> String {
        switch browser.engine {
        case .chromium:
            chromiumOnTab("\(evaluateHandler)(onrTabID, onrCode)", browser,
                          "return execute onrTab javascript onrCode")
        case .safari:
            safariOnTab("\(evaluateHandler)(onrTabID, onrCode)", browser, "return do JavaScript onrCode in onrTab")
        }
    }

    /// Chromium only: a `javascript:` address is what runs in the page's own world.
    static func navigate(_ browser: BrowserApp) -> String {
        chromiumOnTab("\(navigateHandler)(onrTabID, onrAddress)", browser, """
            set URL of onrTab to onrAddress
            return "sent"
            """)
    }

    static func literal(_ text: String) -> String {
        "\"" + text.replacing("\\", with: "\\\\").replacing("\"", with: "\\\"") + "\""
    }

    /// Without the running check, `tell` would launch a browser the user has closed.
    private static func handler(_ signature: String, _ browser: BrowserApp, _ body: String) -> String {
        let application = "application id \(literal(browser.bundleID))"
        let name = signature.prefix { $0 != "(" }
        return """
            on \(signature)
              if \(application) is not running then return "\(notRunning)"
              tell \(application)
            \(body)
              end tell
              return "\(noTab)"
            end \(name)
            """
    }

    private static let chromiumList = """
        set onrOut to ""
        repeat with onrWindow in windows
          repeat with onrTab in tabs of onrWindow
            if URL of onrTab starts with "\(tabAddressPrefix)" then
              set onrOut to onrOut & ((id of onrTab) as text) & linefeed
            end if
          end repeat
        end repeat
        return onrOut
        """

    private static func chromiumOnTab(_ signature: String, _ browser: BrowserApp, _ action: String) -> String {
        handler(signature, browser, """
            repeat with onrWindow in windows
              repeat with onrTab in tabs of onrWindow
                if ((id of onrTab) as text) is onrTabID then
                  if URL of onrTab does not start with "\(tabAddressPrefix)" then return "\(noTab)"
                  \(action)
                end if
              end repeat
            end repeat
            """)
    }

    // Safari tabs have no ID, so one is made of the window's ID and the tab's position.
    private static let safariList = """
        set onrOut to ""
        repeat with onrWindow in windows
          try
            repeat with onrIndex from 1 to count of tabs of onrWindow
              if URL of tab onrIndex of onrWindow starts with "\(tabAddressPrefix)" then
                set onrOut to onrOut & ((id of onrWindow) as text) & "/" & (onrIndex as text) & linefeed
              end if
            end repeat
          end try
        end repeat
        return onrOut
        """

    private static func safariOnTab(_ signature: String, _ browser: BrowserApp, _ action: String) -> String {
        handler(signature, browser, """
            set AppleScript's text item delimiters to "/"
            set onrParts to text items of onrTabID
            set onrTab to tab ((item 2 of onrParts) as integer) of window id ((item 1 of onrParts) as integer)
            if URL of onrTab does not start with "\(tabAddressPrefix)" then return "\(noTab)"
            \(action)
            """)
    }
}
