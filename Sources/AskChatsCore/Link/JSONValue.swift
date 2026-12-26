import Foundation

/// Any JSON value, for messages whose shape depends on the method.
public enum JSONValue: Hashable, Sendable, Codable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer()
        if value.decodeNil() { self = .null
        } else if let flag = try? value.decode(Bool.self) { self = .bool(flag)
        } else if let number = try? value.decode(Double.self) { self = .number(number)
        } else if let text = try? value.decode(String.self) { self = .string(text)
        } else if let list = try? value.decode([JSONValue].self) { self = .array(list)
        } else { self = .object(try value.decode([String: JSONValue].self)) }
    }

    public func encode(to encoder: any Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case .null: try value.encodeNil()
        case .bool(let flag): try value.encode(flag)
        case .number(let number):
            // Whole numbers without a fraction, so IDs and counts read back as integers elsewhere.
            if let whole = Int64(exactly: number) { try value.encode(whole) } else { try value.encode(number) }
        case .string(let text): try value.encode(text)
        case .array(let list): try value.encode(list)
        case .object(let fields): try value.encode(fields)
        }
    }

    public subscript(_ key: String) -> JSONValue? { if case .object(let fields) = self { fields[key] } else { nil } }
    public var text: String? { if case .string(let text) = self { text } else { nil } }
    public var double: Double? { if case .number(let number) = self { number } else { nil } }
    public var flag: Bool? { if case .bool(let flag) = self { flag } else { nil } }
    public var list: [JSONValue]? { if case .array(let list) = self { list } else { nil } }

    /// Through `Codable`, for typed parameters and results.
    public static func encoding(_ value: some Encodable) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(value))
    }

    public func decoded<T: Decodable>(as type: T.Type) throws -> T {
        try JSONDecoder().decode(type, from: JSONEncoder().encode(self))
    }
}
