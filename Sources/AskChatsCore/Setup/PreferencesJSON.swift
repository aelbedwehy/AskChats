import Foundation

/// Changes one flag in a Chromium `Preferences` file by editing only its bytes. Parsing the file and
/// writing it out again could round large numbers or reorder what the browser wrote.
enum PreferencesJSON {
    private static let section = "browser"
    private static let key = "allow_javascript_apple_events"

    struct Malformed: Error {}

    /// The flag as the browser would read it. Chromium leaves it out while off.
    static func flag(in data: Data) throws -> Bool {
        let bytes = try validated(data)
        let top = try members(bytes, at: skipSpace(bytes, 0))
        guard let browser = top.last(where: { $0.key == section }) else { return false }
        let inner = try members(bytes, at: browser.value.lowerBound)
        guard let found = inner.last(where: { $0.key == key }) else { return false }
        return Array(bytes[found.value]) == Array("true".utf8)
    }

    /// The new file contents, or `nil` when the flag already has this value.
    static func setting(_ value: Bool, in data: Data) throws -> Data? {
        guard try flag(in: data) != value else { return nil }
        var bytes = [UInt8](data)
        let start = skipSpace(bytes, 0)
        let top = try members(bytes, at: start)
        let text = Array(String(value).utf8)
        if let browser = top.last(where: { $0.key == section }) {
            let inner = try members(bytes, at: browser.value.lowerBound)
            if let found = inner.last(where: { $0.key == key }) {
                bytes.replaceSubrange(found.value, with: text)
            } else {
                let member = "\"\(key)\":\(value)" + (inner.isEmpty ? "" : ",")
                bytes.insert(contentsOf: member.utf8, at: browser.value.lowerBound + 1)
            }
        } else {
            let member = "\"\(section)\":{\"\(key)\":\(value)}" + (top.isEmpty ? "" : ",")
            bytes.insert(contentsOf: member.utf8, at: start + 1)
        }
        return Data(bytes)
    }

    /// Only a well-formed object is edited, so the scanning below can rely on the structure.
    private static func validated(_ data: Data) throws -> [UInt8] {
        guard (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else { throw Malformed() }
        return [UInt8](data)
    }

    private static func members(_ bytes: [UInt8], at open: Int) throws -> [(key: String, value: Range<Int>)] {
        guard open < bytes.count, bytes[open] == UInt8(ascii: "{") else { throw Malformed() }
        var found: [(key: String, value: Range<Int>)] = []
        var index = skipSpace(bytes, open + 1)
        while index < bytes.count, bytes[index] == UInt8(ascii: "\"") {
            let keyEnd = endOfString(bytes, index)
            let text = Data(bytes[index..<keyEnd])
            guard let name = (try? JSONSerialization.jsonObject(with: text, options: .fragmentsAllowed)) as? String
            else { throw Malformed() }
            let colon = skipSpace(bytes, keyEnd)
            let value = skipSpace(bytes, colon + 1)
            let end = endOfValue(bytes, value)
            found.append((name, value..<end))
            index = skipSpace(bytes, end)
            if index < bytes.count, bytes[index] == UInt8(ascii: ",") { index = skipSpace(bytes, index + 1) }
        }
        return found
    }

    private static func skipSpace(_ bytes: [UInt8], _ from: Int) -> Int {
        var index = from
        while index < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[index]) { index += 1 }
        return index
    }

    private static func endOfString(_ bytes: [UInt8], _ quote: Int) -> Int {
        var index = quote + 1
        while index < bytes.count {
            if bytes[index] == UInt8(ascii: "\\") { index += 2; continue }
            if bytes[index] == UInt8(ascii: "\"") { return index + 1 }
            index += 1
        }
        return bytes.count
    }

    private static func endOfValue(_ bytes: [UInt8], _ from: Int) -> Int {
        var index = from, depth = 0
        while index < bytes.count {
            switch bytes[index] {
            case UInt8(ascii: "\""):
                index = endOfString(bytes, index)
                if depth == 0 { return index }
                continue
            case UInt8(ascii: "{"), UInt8(ascii: "["):
                depth += 1
            case UInt8(ascii: "}"), UInt8(ascii: "]"):
                if depth == 0 { return index }
                depth -= 1
                if depth == 0 { return index + 1 }
            case UInt8(ascii: ","), 0x20, 0x09, 0x0A, 0x0D:
                if depth == 0 { return index }
            default:
                break
            }
            index += 1
        }
        return index
    }
}
