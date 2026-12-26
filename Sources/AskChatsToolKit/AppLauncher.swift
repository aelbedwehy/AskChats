import Foundation

/// Starts the app when a command needs it. Tests give their own, so they never open anything.
public protocol AppLaunching: Sendable {
    func launch() async throws
}

/// Opens AskChats in the background, without bringing it to the front.
public struct AppLauncher: AppLaunching {
    static let bundleID = "com.elbedwehy.askchats"
    private let executable: URL?

    public init(executable: URL? = Bundle.main.executableURL) { self.executable = executable }

    public func launch() async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = Self.arguments(for: executable)
        // In MCP mode nothing but the protocol may reach standard output.
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { throw ToolError.notInstalled }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw ToolError.notInstalled }
    }

    /// The copy of the app this command belongs to, so that a second installed copy is not opened.
    static func arguments(for executable: URL?) -> [String] {
        let background = ["-g", "-j"]
        guard let app = bundle(containing: executable) else { return background + ["-b", bundleID] }
        return background + [app.path]
    }

    /// `nil` unless the command sits in `<app>.app/Contents/Helpers`.
    static func bundle(containing executable: URL?) -> URL? {
        guard let helpers = executable?.resolvingSymlinksInPath().deletingLastPathComponent(),
              helpers.lastPathComponent == "Helpers" else { return nil }
        let contents = helpers.deletingLastPathComponent()
        let app = contents.deletingLastPathComponent()
        return contents.lastPathComponent == "Contents" && app.pathExtension == "app" ? app : nil
    }
}
