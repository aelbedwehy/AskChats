import AskChatsCore
import Darwin

// Firefox starts this command for its extension; nothing but the relay may write to it.
switch FirefoxRelay.start(arguments: Array(CommandLine.arguments.dropFirst())) {
case .firefox: FirefoxHost.run(); exit(0)
case .refused: exit(0)
case .other: break
}

// Lists the WhatsApp sessions on this Mac with masked numbers. Reads no chats.
for source in await CombinedScanner(environment: .live()).scan() {
    let place = [source.appName, source.profileName].compactMap(\.self).joined(separator: " / ")
    print("\(place) | \(source.account?.masked ?? "number unknown") | \(source.readiness)")
}
