import Foundation

/// Forgiving access to one object of the page's JSON: WhatsApp is not strict about value types.
/// Sendable because it only ever holds what JSON parsing produced, and nothing changes it.
public struct JSONObject: @unchecked Sendable {
    let raw: [String: Any]

    init(_ raw: [String: Any]) { self.raw = raw }

    /// `nil` for missing and empty strings.
    func string(_ key: String) -> String? {
        guard let text = raw[key] as? String, !text.isEmpty else { return nil }
        return text
    }

    func number(_ key: String) -> Double? {
        let value = (raw[key] as? NSNumber)?.doubleValue ?? (raw[key] as? String).flatMap(Double.init)
        guard let value, value.isFinite else { return nil }
        return value
    }

    func integer(_ key: String) -> Int64? { number(key).flatMap { Int64(exactly: $0.rounded()) } }

    func bool(_ key: String) -> Bool { (raw[key] as? NSNumber)?.boolValue ?? false }

    func objects(_ key: String) -> [JSONObject] { (raw[key] as? [[String: Any]])?.map(JSONObject.init) ?? [] }

    func strings(_ key: String) -> [String] { (raw[key] as? [Any])?.compactMap { $0 as? String } ?? [] }
}
