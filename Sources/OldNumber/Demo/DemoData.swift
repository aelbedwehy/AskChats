import Foundation
import OldNumberCore

struct DemoChatSeed {
    var chat: Chat
    var lines: [DemoLine]
}

struct DemoAccountSeed {
    var id: AccountID
    var label: String
    var backedUpDaysAgo: Int
    var chats: [DemoChatSeed]
}

enum DemoNumbers {
    static let shop = make("201000000001")
    static let warehouse = make("201000000002")
    /// Signed in on this Mac but never backed up.
    static let newLine = make("201000000003")

    private static func make(_ digits: String) -> AccountID {
        guard let id = AccountID(rawValue: digits) else { preconditionFailure("Invalid demo number \(digits)") }
        return id
    }
}

enum DemoData {
    static let longHistoryCount = 3_200
    static let longChatID = "delivery@g.us"

    static var accounts: [DemoAccountSeed] {
        [
            DemoAccountSeed(id: DemoNumbers.shop, label: "Nile Print Shop", backedUpDaysAgo: 3, chats: shopChats),
            DemoAccountSeed(id: DemoNumbers.warehouse, label: "Warehouse line", backedUpDaysAgo: 16, chats: warehouseChats),
        ]
    }

    private static func chat(_ id: String, _ kind: ChatKind, _ name: String, _ lines: [DemoLine]) -> DemoChatSeed {
        DemoChatSeed(chat: Chat(id: id, kind: kind, name: name), lines: lines)
    }

    private static var deliveryGroup: DemoChatSeed {
        var history = DemoHistory(seed: 7)
        let older = history.lines(
            count: longHistoryCount - DemoShowcase.lines.count, endMinutesAgo: 2_000, people: DemoShowcase.people)
        return chat(longChatID, .group, "Delivery team", older + DemoShowcase.lines)
    }

    private static var shopChats: [DemoChatSeed] {
        [deliveryGroup] + DemoShopChats.people + DemoShopChats.others
    }

    private static var warehouseChats: [DemoChatSeed] {
        var archived = chat("201000000052@c.us", .person, "Dina — Accounting", [
            .from("Dina", 40_000, "كشف حساب شهر أكتوبر جاهز"),
            .me(39_990, "Thanks Dina, received."),
        ])
        archived.chat.isArchived = true
        return [
            chat("pickups@g.us", .group, "Warehouse pickups", [
                .from("Hany", 400, "العربية هتيجي الساعة ١١"),
                .from("Samar", 390, "Gate 3 is closed today, use Gate 1."),
                .me(385, "تمام"),
            ]),
            chat("201000000041@c.us", .person, "Karim (driver)", [
                .me(3_000, "Are you free on Thursday morning?"),
                .from("Karim", 2_990, "أيوه فاضي من ٩"),
                .from("Karim", 2_989, "👌"),
            ]),
            chat("201000000044@c.us", .person, "+20 100 000 0044", [
                .from("+20 100 000 0044", 9_000, "Hello, do you sell thermal rolls 80mm?"),
                .me(8_990, "Yes, box of 50. تحب أبعتلك السعر؟"),
            ]),
            archived,
        ]
    }
}
