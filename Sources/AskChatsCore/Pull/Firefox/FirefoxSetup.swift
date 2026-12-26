import Foundation

public enum FirefoxSetupError: Error, Equatable, LocalizedError {
    case toolMissing

    public var errorDescription: String? {
        "AskChats cannot find its helper. Move AskChats to the Applications folder, open it from there and try again."
    }
}

/// The small file that lets Firefox start AskChats' helper for the extension, and no other add-on.
public struct FirefoxSetup: Sendable {
    public static let hostName = "com.elbedwehy.askchats"
    public static let extensionID = "askchats@elbedwehy.com"
    public static let extensionSteps = "Add the AskChats extension to Firefox and allow it on web.whatsapp.com, "
        + "then keep AskChats open and scan again. It can take a minute to connect."

    public struct Status: Sendable, Equatable {
        public var isInstalled: Bool
        public var isConnected: Bool
    }

    public let manifest: URL
    public let tool: URL

    public init(tool: URL = FirefoxSetup.bundledTool(),
                home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.tool = tool
        manifest = home.appendingPathComponent(
            "Library/Application Support/Mozilla/NativeMessagingHosts/\(Self.hostName).json")
    }

    /// Where the app carries the `askchats` command.
    public static func bundledTool(in bundle: Bundle = .main) -> URL {
        bundle.bundleURL.appendingPathComponent("Contents/Helpers/askchats")
    }

    private struct Manifest: Codable, Equatable {
        var name: String
        var description: String
        var path: String
        var type: String
        var allowed_extensions: [String]
    }

    private var wanted: Manifest {
        Manifest(name: Self.hostName, description: "Connects the AskChats extension to the AskChats app.",
                 path: tool.path, type: "stdio", allowed_extensions: [Self.extensionID])
    }

    private var current: Manifest? {
        (try? Data(contentsOf: manifest)).flatMap { try? JSONDecoder().decode(Manifest.self, from: $0) }
    }

    /// `false` also when the file points at a helper that has moved.
    public var isInstalled: Bool { current == wanted && FileManager.default.isExecutableFile(atPath: tool.path) }

    public func install() throws {
        guard FileManager.default.isExecutableFile(atPath: tool.path) else { throw FirefoxSetupError.toolMissing }
        try FileManager.default.createDirectory(
            at: manifest.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(wanted).write(to: manifest, options: .atomic)
    }

    /// Removes the file only when it is the one AskChats writes.
    public func remove() throws {
        guard current?.name == Self.hostName else { return }
        try FileManager.default.removeItem(at: manifest)
    }

    public func status(_ bridge: FirefoxBridge = .shared) async -> Status {
        Status(isInstalled: isInstalled, isConnected: await bridge.isConnected)
    }
}
