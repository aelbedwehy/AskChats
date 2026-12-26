import Foundation

struct HTMLFormat: ChatFormat {
    let timeZone: TimeZone
    let footer = "</main>\n</body>\n</html>\n"

    func header(chat: Chat) -> String {
        let name = Self.escape(chat.name)
        return """
            <!doctype html>
            <html>
            <head>
            <meta charset="utf-8">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <title>\(name)</title>
            <style>
            \(Self.style)
            </style>
            </head>
            <body>
            <main>
            <h1 dir="auto">\(name)</h1>

            """
    }

    func entry(_ archived: ArchivedMessage, in chat: Chat) -> String {
        let message = archived.message
        var parts = ["<header><b dir=\"auto\">\(Self.escape(sender(message, in: chat)))</b> "
            + "<time>\(time(message.sentAt))</time> <em>\(marks(message))</em></header>"]
        if let quoted = message.quotedText { parts.append("<blockquote dir=\"auto\">\(Self.escape(quoted))</blockquote>") }
        if let attachment = attachment(message) { parts.append("<p class=\"file\" dir=\"auto\">\(Self.escape(attachment))</p>") }
        if let text = message.text { parts.append("<p class=\"text\" dir=\"auto\">\(Self.escape(text))</p>") }
        if let reactions = reactionLine(archived.reactions) {
            parts.append("<footer dir=\"auto\">\(Self.escape(reactions))</footer>")
        }
        let side = message.isFromMe ? "mine" : "theirs"
        return "<article class=\"\(side)\">\n\(parts.joined(separator: "\n"))\n</article>\n"
    }

    static func escape(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.utf8.count)
        for scalar in text.unicodeScalars {
            switch scalar {
            case "&": result += "&amp;"
            case "<": result += "&lt;"
            case ">": result += "&gt;"
            case "\"": result += "&quot;"
            case "'": result += "&#39;"
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    private static let style = """
        :root { color-scheme: light dark; --page: #efe9e0; --theirs: #ffffff; --mine: #d9f4c7; --ink: #14201b; --soft: #5d6b64; }
        @media (prefers-color-scheme: dark) {
          :root { --page: #101614; --theirs: #1d2724; --mine: #134a39; --ink: #e8eeea; --soft: #9bada4; }
        }
        body { margin: 0; background: var(--page); color: var(--ink); font: 15px/1.45 -apple-system, sans-serif; }
        main { max-width: 720px; margin: 0 auto; padding: 16px; display: flex; flex-direction: column; gap: 8px; }
        article { max-width: 80%; padding: 8px 12px; border-radius: 12px; overflow-wrap: anywhere; }
        article.theirs { align-self: flex-start; background: var(--theirs); }
        article.mine { align-self: flex-end; background: var(--mine); }
        p, blockquote { margin: 4px 0; white-space: pre-wrap; }
        blockquote { padding-inline-start: 8px; border-inline-start: 3px solid var(--soft); color: var(--soft); }
        header, time, em, footer, .file { color: var(--soft); font-size: 13px; }
        header b { color: var(--ink); }
        """
}
