import Testing
@testable import AskChatsCore

@Test func appHasAName() { #expect(!AppInfo.name.isEmpty) }
