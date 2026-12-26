import AskChatsCore

struct DemoScanner: SourceScanner {
    var mac = DemoMac()

    func scan() async -> [DetectedSource] { mac.sources() }

    static let sources: [DetectedSource] = DemoMac().sources()
}
