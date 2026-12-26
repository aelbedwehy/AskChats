import Foundation

/// What `askchats firefox-host` does: passes messages between Firefox and the running app.
public enum FirefoxRelay {
    /// Firefox refuses a larger message from a helper.
    public static let browserLimit = 1024 * 1024

    public enum Start: Equatable, Sendable {
        case firefox
        /// Named like a start by Firefox, but not for this extension: end without a word.
        case refused
        case other
    }

    /// Firefox starts a helper with the path of its manifest and the extension's ID; a manifest cannot
    /// carry a subcommand. `arguments` are those after the program's name.
    public static func start(arguments: [String]) -> Start {
        if arguments.first == "firefox-host" { return .firefox }
        guard let file = arguments.first, file.hasSuffix("/\(FirefoxSetup.hostName).json") else { return .other }
        return arguments.count == 2 && arguments[1] == FirefoxSetup.extensionID ? .firefox : .refused
    }

    /// Says hello for Firefox, then relays until either side closes.
    public static func run(browser: LinkChannel, app: LinkChannel) {
        let hello = LinkMessage(id: 0, method: "hello", params: .object(["role": .string("firefox")]))
        guard let greeting = try? JSONEncoder().encode(hello), (try? app.send(greeting)) != nil else { return }
        let ended = DispatchSemaphore(value: 0)
        forward(ended) {
            while let body = try browser.receive() {
                // The extension only answers; a request from it is not passed on.
                if head(of: body)?.method == nil { try app.send(body) }
            }
        }
        forward(ended) {
            while let body = try app.receive() {
                let head = head(of: body)
                if head?.id == 0, head?.method == nil { continue }
                if body.count <= browserLimit {
                    try browser.send(body)
                } else if let id = head?.id, head?.method != nil {
                    let refusal = LinkMessage(id: id, error: "The request is too large for Firefox.")
                    try app.send(try JSONEncoder().encode(refusal))
                }
            }
        }
        ended.wait()
    }

    private struct Head: Decodable {
        var id: Int
        var method: String?
    }

    private static func head(of body: Data) -> Head? { try? JSONDecoder().decode(Head.self, from: body) }

    private static func forward(_ ended: DispatchSemaphore, _ work: @escaping @Sendable () throws -> Void) {
        Thread {
            // A broken side ends the relay the same way a closed one does.
            try? work()
            ended.signal()
        }.start()
    }
}
