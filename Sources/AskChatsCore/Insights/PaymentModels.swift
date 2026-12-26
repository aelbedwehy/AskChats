import Foundation

public enum PaymentProvider: String, Codable, Sendable, CaseIterable {
    case instaPay, vodafoneCash, orangeCash, etisalatCash, bankTransfer, other

    public var title: String {
        switch self {
        case .instaPay: "InstaPay"
        case .vodafoneCash: "Vodafone Cash"
        case .orangeCash: "Orange Cash"
        case .etisalatCash: "Etisalat Cash"
        case .bankTransfer: "Bank transfer"
        case .other: "Other"
        }
    }
}

public enum PaymentConfidence: String, Codable, Sendable, CaseIterable, Comparable {
    case low, medium, high

    public static func < (a: Self, b: Self) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }
}

/// Where the words came from, which decides how much they can be trusted.
public enum PaymentEvidence: String, Codable, Sendable {
    /// Read from a picture, such as a receipt screenshot.
    case screenshot
    /// Only written in a message.
    case claimed
}

public enum PaymentDirection: String, Codable, Sendable {
    /// The other side sent the message, so the money is taken to be coming in.
    case received
    /// The message is from the number's owner.
    case sent
}

/// What the words of one picture or message say about a payment.
public struct ParsedPayment: Codable, Sendable, Hashable {
    public var amount: Decimal
    /// ISO code, such as `EGP`.
    public var currency: String
    public var provider: PaymentProvider
    public var reference: String?
    /// The date printed in the text, which may differ from when the message was sent.
    public var paidAt: Date?
    public var sender: String?
    public var receiver: String?
    public var confidence: PaymentConfidence
    public var reasons: [String]

    public init(
        amount: Decimal, currency: String = "EGP", provider: PaymentProvider = .other, reference: String? = nil,
        paidAt: Date? = nil, sender: String? = nil, receiver: String? = nil,
        confidence: PaymentConfidence = .low, reasons: [String] = []
    ) {
        self.amount = amount; self.currency = currency; self.provider = provider; self.reference = reference
        self.paidAt = paidAt; self.sender = sender; self.receiver = receiver
        self.confidence = confidence; self.reasons = reasons
    }
}
