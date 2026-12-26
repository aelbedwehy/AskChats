import Foundation
import os

/// The few choices the screens keep between launches. The demo keeps them in memory only.
struct Preferences: Sendable {
    enum Key: String {
        case files = "sync.files"
        case firstRunDone = "firstRun.done"
        case attempts = "sync.attempts"
    }

    private let read: @Sendable (Key) -> [String]?
    private let write: @Sendable ([String], Key) -> Void

    func strings(_ key: Key) -> [String]? { read(key) }
    func set(_ value: [String], for key: Key) { write(value, key) }

    func flag(_ key: Key) -> Bool { read(key) != nil }
    func setFlag(_ key: Key) { write([], key) }

    static func live() -> Preferences {
        Preferences(
            read: { UserDefaults.standard.stringArray(forKey: $0.rawValue) },
            write: { UserDefaults.standard.set($0, forKey: $1.rawValue) })
    }

    static func memory() -> Preferences {
        let values = OSAllocatedUnfairLock<[String: [String]]>(initialState: [:])
        return Preferences(
            read: { key in values.withLock { $0[key.rawValue] } },
            write: { value, key in values.withLock { $0[key.rawValue] = value } })
    }
}
