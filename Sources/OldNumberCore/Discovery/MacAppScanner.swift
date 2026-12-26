import Foundation

/// Finds the WhatsApp Mac app. Reads only group membership, to work out the number.
///
/// On macOS 14 and later the first look into another app's group container can show a system prompt.
public struct MacAppScanner: SourceScanner {
    let environment: ScanEnvironment

    public init(environment: ScanEnvironment) { self.environment = environment }

    public func scan() async -> [DetectedSource] {
        let file = environment.home.appendingPathComponent(MacAppDatabase.relativePath)
        switch MacAppDatabase.access(file) {
        case .missing: return []
        case .denied: return [source(file, account: nil, readiness: .needsPermission(Self.accessSteps))]
        case .readable:
            do {
                let account = try await MacAppDatabase.openReadOnly(file).read { try MacAppDatabase.owner($0) }
                return [source(file, account: account, readiness: .ready)]
            } catch {
                return [source(file, account: nil, readiness: .notSupportedYet(
                    "This version of WhatsApp stores its chats in a way OldNumber cannot read."))]
            }
        }
    }

    static let accessSteps = "Open System Settings > Privacy & Security > Full Disk Access, "
        + "add OldNumber and turn it on, then quit and reopen OldNumber."

    private func source(_ file: URL, account: AccountID?, readiness: Readiness) -> DetectedSource {
        DetectedSource(
            id: MacAppDatabase.bundleID, kind: .whatsAppMacApp, appName: "WhatsApp",
            bundleID: MacAppDatabase.bundleID, account: account, readiness: readiness, dataLocation: file)
    }
}
