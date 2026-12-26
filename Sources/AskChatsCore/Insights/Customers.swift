import Foundation
import GRDB

public struct CustomerQuery: Codable, Sendable, Hashable {
    /// `nil` means every number.
    public var accounts: [AccountID]?
    /// New customers: the first archived message is at or after this.
    public var firstSeenFrom: Date?
    /// And before this.
    public var firstSeenTo: Date?
    public var paidOnly: Bool
    /// Only people who have written nothing since this date.
    public var silentSince: Date?
    /// Part of a name or of a phone number.
    public var search: String?
    public var limit: Int

    public init(
        accounts: [AccountID]? = nil, firstSeenFrom: Date? = nil, firstSeenTo: Date? = nil, paidOnly: Bool = false,
        silentSince: Date? = nil, search: String? = nil, limit: Int = 100
    ) {
        self.accounts = accounts; self.firstSeenFrom = firstSeenFrom; self.firstSeenTo = firstSeenTo
        self.paidOnly = paidOnly; self.silentSince = silentSince; self.search = search; self.limit = limit
    }
}

public struct CustomerChat: Codable, Sendable, Hashable {
    public var account: AccountID
    public var chatID: String
}

public struct CurrencyAmount: Codable, Sendable, Hashable {
    public var currency: String
    public var amount: Decimal
}

/// One person, across every number that has a chat with them.
public struct Customer: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    /// Digits with the country code.
    public var phone: String?
    /// WhatsApp only gave a private ID for this person.
    public var phoneUnknown: Bool
    public var name: String?
    public var chats: [CustomerChat]
    /// Which of the owner's numbers they talk to.
    public var numbers: [AccountID]
    public var firstMessageAt: Date?
    public var lastMessageAt: Date?
    public var lastReceivedAt: Date?
    public var messagesReceived: Int
    public var messagesSent: Int
    /// From screenshots of high or medium confidence that they sent.
    public var paid: [CurrencyAmount]
    public var paymentCount: Int
    /// Claims in words and unclear screenshots, not counted in `paid`.
    public var unconfirmedPaymentCount: Int
    /// The first message is at the very start of the archive, so they may have written before it.
    public var mayBeOlder: Bool
}

public struct ArchiveStart: Codable, Sendable, Hashable {
    public var account: AccountID
    public var archiveStartsAt: Date?
}

public struct CustomerList: Codable, Sendable, Hashable {
    /// Most recent conversation first.
    public var customers: [Customer]
    /// How many match, before the limit.
    public var total: Int
    public var archiveStarts: [ArchiveStart]
}

public enum Customers {
    public static func list(
        _ store: ArchiveStore, _ query: CustomerQuery = CustomerQuery(), timeZone: TimeZone = .current
    ) throws -> CustomerList {
        try store.database.read { db in
            let people = try PeopleDirectory(db)
            let numbers = try InsightSQL.accounts(db, query.accounts)
            let starts = try CustomerData.starts(db, numbers: numbers)
            var customers = try CustomerData.people(db, numbers: numbers, people: people, starts: starts)
            CustomerData.addPayments(
                try Payments.records(db, accounts: query.accounts, people: people, timeZone: timeZone), to: &customers)
            let matching = customers.values.filter { matches($0, query) }.sorted {
                ($0.lastMessageAt ?? .distantPast, $0.id) > ($1.lastMessageAt ?? .distantPast, $1.id)
            }
            return CustomerList(
                customers: Array(matching.prefix(max(query.limit, 0))), total: matching.count,
                archiveStarts: numbers.compactMap { number in
                    AccountID(rawValue: number).map { ArchiveStart(account: $0, archiveStartsAt: starts[number]) }
                })
        }
    }

    private static func matches(_ customer: Customer, _ query: CustomerQuery) -> Bool {
        guard Payments.isInside(customer.firstMessageAt, from: query.firstSeenFrom, to: query.firstSeenTo) else { return false }
        if query.paidOnly, customer.paymentCount == 0 { return false }
        if let since = query.silentSince {
            guard let last = customer.lastReceivedAt ?? customer.firstMessageAt, last < since else { return false }
        }
        guard let search = query.search?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty else { return true }
        let wanted = SearchText.normalize(search)
        if SearchText.normalize(customer.name ?? "").contains(wanted) { return true }
        // A local number such as 010… is stored with the country code.
        let digits = String(search.compactMap { $0.wholeNumberValue.map { Character(String($0)) } }.drop { $0 == "0" })
        let isNumber = search.allSatisfy { $0.isNumber || " +-()".contains($0) }
        return isNumber && !digits.isEmpty && customer.phone?.contains(digits) == true
    }
}
