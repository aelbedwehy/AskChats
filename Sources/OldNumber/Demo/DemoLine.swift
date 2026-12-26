import Foundation
import OldNumberCore

/// A compact description of one invented message.
struct DemoLine {
    /// `nil` means the message is from me.
    var sender: String?
    var minutesAgo: Int
    var kind: MessageKind = .text
    var text: String?
    var media: MediaInfo?
    /// How many lines back the quoted message is.
    var quoting: Int?
    var isForwarded = false
    var isEdited = false
    var isStarred = false
    var isDeleted = false
    var reactions: [String] = []

    static func me(_ minutesAgo: Int, _ text: String?) -> DemoLine {
        DemoLine(sender: nil, minutesAgo: minutesAgo, text: text)
    }

    static func from(_ sender: String, _ minutesAgo: Int, _ text: String?) -> DemoLine {
        DemoLine(sender: sender, minutesAgo: minutesAgo, text: text)
    }

    func with(_ change: (inout DemoLine) -> Void) -> DemoLine {
        var copy = self
        change(&copy)
        return copy
    }

    func kind(_ kind: MessageKind, media: MediaInfo? = nil) -> DemoLine {
        with { $0.kind = kind; $0.media = media }
    }

    func quoting(_ linesBack: Int) -> DemoLine { with { $0.quoting = linesBack } }
    func reacted(_ emoji: String...) -> DemoLine { with { $0.reactions = emoji } }
    var forwarded: DemoLine { with { $0.isForwarded = true } }
    var edited: DemoLine { with { $0.isEdited = true } }
    var starred: DemoLine { with { $0.isStarred = true } }
    var deleted: DemoLine { with { $0.isDeleted = true } }
}
