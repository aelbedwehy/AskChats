import Testing
@testable import OldNumberCore

@Test func appHasAName() { #expect(!AppInfo.name.isEmpty) }
