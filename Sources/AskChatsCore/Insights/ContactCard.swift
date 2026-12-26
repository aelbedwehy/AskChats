import Foundation
import GRDB

/// A name and a phone number, for a contacts file.
public struct ContactCard: Codable, Sendable, Hashable {
    public var name: String?
    /// Digits with the country code.
    public var phone: String

    public init(name: String?, phone: String) {
        self.name = name; self.phone = phone
    }

    /// `nil` when the customer's phone is unknown.
    public init?(_ customer: Customer) {
        guard let phone = customer.phone else { return nil }
        self.init(name: customer.name, phone: phone)
    }
}

extension ContactCard {
    /// Everyone there is a chat with or a saved contact for, once per phone, by name.
    public static func list(_ store: ArchiveStore, accounts: [AccountID]? = nil) throws -> [ContactCard] {
        try store.database.read { db in
            let people = try PeopleDirectory(db)
            let filter = InsightSQL.within("account", try InsightSQL.accounts(db, accounts))
            let rows = try Row.fetchCursor(db, sql: """
                SELECT account, id FROM contact WHERE \(filter.sql)
                UNION SELECT account, id FROM chat WHERE kind = 'person' AND \(filter.sql)
                ORDER BY account, id
                """, arguments: filter.arguments + filter.arguments)
            var names: [String: String?] = [:]
            while let row = try rows.next() {
                let account: String = row["account"], id: String = row["id"]
                guard people.kind(account: account, chatID: id) == .person,
                      let phone = people.phone(account: account, id: id), !people.ownNumbers.contains(phone) else { continue }
                if names[phone]?.flatMap({ $0 }) == nil { names[phone] = .some(people.name(account: account, id: id)) }
            }
            return names.map { ContactCard(name: $0.value, phone: $0.key) }.sorted {
                ($0.name == nil ? 1 : 0, $0.name ?? "", $0.phone) < ($1.name == nil ? 1 : 0, $1.name ?? "", $1.phone)
            }
        }
    }
}
