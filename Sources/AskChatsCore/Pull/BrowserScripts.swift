/// The AppleScript used to drive a browser. The only text built into a script is the browser's
/// bundle ID, which comes from the catalog; tab IDs and JavaScript are passed as arguments.
enum BrowserScripts {
    static let tabAddressPrefix = "https://web.whatsapp.com/"
    static let notRunning = "ASKC_NOT_RUNNING"
    static let noTab = "ASKC_NO_TAB"

    /// `listTabs` returns one tab ID per line.
    static let listHandler = "askclisttabs"
    static let evaluateHandler = "askcevaluate"
    static let navigateHandler = "askcnavigate"

    static func listTabs(_ browser: BrowserApp) -> String {
        switch browser.engine {
        case .chromium: handler("\(listHandler)()", browser, chromiumList)
        case .safari: handler("\(listHandler)()", browser, safariList)
        }
    }

    static func evaluate(_ browser: BrowserApp) -> String {
        switch browser.engine {
        case .chromium:
            chromiumOnTab("\(evaluateHandler)(askcTabID, askcCode)", browser,
                          "return execute askcTab javascript askcCode")
        case .safari:
            safariOnTab("\(evaluateHandler)(askcTabID, askcCode)", browser, "return do JavaScript askcCode in askcTab")
        }
    }

    /// Chromium only: a `javascript:` address is what runs in the page's own world.
    static func navigate(_ browser: BrowserApp) -> String {
        chromiumOnTab("\(navigateHandler)(askcTabID, askcAddress)", browser, """
            set URL of askcTab to askcAddress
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
        set askcOut to ""
        repeat with askcWindow in windows
          repeat with askcTab in tabs of askcWindow
            if URL of askcTab starts with "\(tabAddressPrefix)" then
              set askcOut to askcOut & ((id of askcTab) as text) & linefeed
            end if
          end repeat
        end repeat
        return askcOut
        """

    private static func chromiumOnTab(_ signature: String, _ browser: BrowserApp, _ action: String) -> String {
        handler(signature, browser, """
            repeat with askcWindow in windows
              repeat with askcTab in tabs of askcWindow
                if ((id of askcTab) as text) is askcTabID then
                  if URL of askcTab does not start with "\(tabAddressPrefix)" then return "\(noTab)"
                  \(action)
                end if
              end repeat
            end repeat
            """)
    }

    // Safari tabs have no ID, so one is made of the window's ID and the tab's position.
    private static let safariList = """
        set askcOut to ""
        repeat with askcWindow in windows
          try
            repeat with askcIndex from 1 to count of tabs of askcWindow
              if URL of tab askcIndex of askcWindow starts with "\(tabAddressPrefix)" then
                set askcOut to askcOut & ((id of askcWindow) as text) & "/" & (askcIndex as text) & linefeed
              end if
            end repeat
          end try
        end repeat
        return askcOut
        """

    private static func safariOnTab(_ signature: String, _ browser: BrowserApp, _ action: String) -> String {
        handler(signature, browser, """
            set AppleScript's text item delimiters to "/"
            set askcParts to text items of askcTabID
            set askcTab to tab ((item 2 of askcParts) as integer) of window id ((item 1 of askcParts) as integer)
            if URL of askcTab does not start with "\(tabAddressPrefix)" then return "\(noTab)"
            \(action)
            """)
    }
}
