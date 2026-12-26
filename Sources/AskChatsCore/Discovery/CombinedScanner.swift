import Foundation

/// Runs every scanner at once and returns the results in a steady order.
public struct CombinedScanner: SourceScanner {
    let scanners: [any SourceScanner]

    public init(scanners: [any SourceScanner]) { self.scanners = scanners }

    public init(environment: ScanEnvironment) {
        self.init(scanners: [
            ChromiumScanner(environment: environment),
            SafariScanner(environment: environment),
            MacAppScanner(environment: environment),
            EmbeddedWhatsAppScanner(environment: environment),
        ])
    }

    public func scan() async -> [DetectedSource] {
        let found = await withTaskGroup(of: [DetectedSource].self) { group in
            for scanner in scanners {
                group.addTask { await scanner.scan() }
            }
            return await group.reduce(into: []) { $0 += $1 }
        }
        return found.sorted { Self.order($0) < Self.order($1) }
    }

    private static func order(_ source: DetectedSource) -> (Int, String, String, String) {
        let rank = switch source.kind {
        case .chromiumBrowser: 0
        case .safari: 1
        case .whatsAppMacApp: 2
        case .firefox: 3
        case .otherApp: 4
        }
        return (rank, source.appName.lowercased(), source.profileID ?? "", source.id)
    }
}
