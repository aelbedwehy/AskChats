import OldNumberCore

// Lists the WhatsApp sessions on this Mac with masked numbers. Reads no chats.
for source in await CombinedScanner(environment: .live()).scan() {
    let place = [source.appName, source.profileName].compactMap(\.self).joined(separator: " / ")
    print("\(place) | \(source.account?.masked ?? "number unknown") | \(source.readiness)")
}
