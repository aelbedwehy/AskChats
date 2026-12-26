import OldNumberCore

enum PhoneFormat {
    /// `+20 100 000 0001` for Egyptian mobiles, plain `+digits` for anything else.
    static func display(_ account: AccountID) -> String {
        let digits = account.rawValue
        guard digits.hasPrefix("20"), digits.count == 12 else { return "+" + digits }
        let local = digits.dropFirst(2)
        return "+20 \(local.prefix(3)) \(local.dropFirst(3).prefix(3)) \(local.suffix(4))"
    }

    /// Wrapped in a left-to-right isolate so the groups do not reorder inside right-to-left text.
    static func isolated(_ account: AccountID) -> String {
        "\u{2066}" + display(account) + "\u{2069}"
    }
}
