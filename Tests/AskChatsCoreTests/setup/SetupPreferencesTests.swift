import Foundation
import Testing
@testable import AskChatsCore

private let flag = "\"allow_javascript_apple_events\""
/// Numbers a Double cannot hold, escapes, other scripts and look-alike keys, all to survive untouched.
private let awkward = #"""
{"big":9223372036854775807,"huge":18446744073709551615,"time":"13350000000000001","tiny":1e-7,"tenth":0.1,
 "text":"مرحبا 👋 ا \/ \" } { ] \\","nested":{"browser":{"allow_javascript_apple_events":false},"list":[1,[{}],"}"]},
 "browser":{"window":{"x":-3,"big":12345678901234567},"allow_javascript_apple_events":false,"z":null},"last":true}
"""#

private func setting(_ value: Bool, _ text: String) throws -> String? {
    try PreferencesJSON.setting(value, in: Data(text.utf8)).map { String(decoding: $0, as: UTF8.self) }
}

@Suite struct SetupPreferencesTests {
    @Test func onlyTheFlagsOwnBytesChange() throws {
        let expected = awkward.replacingOccurrences(
            of: "567},\(flag):false", with: "567},\(flag):true")
        #expect(expected != awkward)
        let changed = try #require(try setting(true, awkward))
        #expect(changed == expected)
        #expect(try setting(false, changed) == awkward)
        #expect(changed.contains("9223372036854775807") && changed.contains("18446744073709551615"))
    }

    @Test(arguments: [
        (#"{"browser":{"a":1},"n":2}"#, #"{"browser":{"allow_javascript_apple_events":true,"a":1},"n":2}"#),
        (#"{"browser":{}}"#, #"{"browser":{"allow_javascript_apple_events":true}}"#),
        (#"{"n":12345678901234567890}"#, #"{"browser":{"allow_javascript_apple_events":true},"n":12345678901234567890}"#),
        (" {} ", #" {"browser":{"allow_javascript_apple_events":true}} "#),
    ])
    func aMissingFlagIsAdded(before: String, after: String) throws {
        #expect(try setting(true, before) == after)
        #expect(try PreferencesJSON.flag(in: Data(after.utf8)))
    }

    @Test func nothingIsWrittenWhenTheValueIsAlreadyThere() throws {
        #expect(try setting(true, #"{"browser":{"allow_javascript_apple_events":true}}"#) == nil)
        #expect(try setting(false, #"{"browser":{}}"#) == nil)
        #expect(try setting(false, "{}") == nil)
    }

    @Test(arguments: ["", "[]", "{", #"{"browser":1}"#, #"{"browser":{"a":}}"#])
    func anUnfamiliarFileIsRefused(text: String) {
        #expect(throws: PreferencesJSON.Malformed.self) { try setting(true, text) }
    }
}
