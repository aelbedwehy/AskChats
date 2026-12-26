import Foundation

/// Read-only view of a LevelDB folder. It never takes the database's lock and never writes,
/// so it is safe while the browser is running.
public struct LevelDBReader: Sendable {
    static let maximumFileSize = 256 * 1024 * 1024
    let folder: URL

    public init(folder: URL) { self.folder = folder }

    /// The live value of every key accepted by `wanted`: the highest sequence number wins,
    /// and keys whose newest record is a deletion are left out.
    public func entries(where wanted: (Data) -> Bool = { _ in true }) throws -> [Data: Data] {
        var newest: [Data: LevelDBRecord] = [:]
        for file in try files() {
            guard let bytes = try contents(of: file) else { continue }
            let visit: (LevelDBRecord) -> Void = { record in
                guard wanted(record.key), record.sequence >= newest[record.key]?.sequence ?? 0 else { return }
                newest[record.key] = record
            }
            if file.pathExtension == "log" {
                try LevelDBLog.read(bytes, visit)
            } else {
                try LevelDBTable.read(bytes, visit)
            }
        }
        return newest.compactMapValues(\.value)
    }

    private func files() throws -> [URL] {
        do {
            return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                .filter { ["ldb", "sst", "log"].contains($0.pathExtension) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
        } catch {
            throw LevelDBError.unreadable("folder cannot be listed")
        }
    }

    /// `nil` when the file was removed by a compaction after it was listed.
    private func contents(of file: URL) throws -> [UInt8]? {
        do {
            let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= Self.maximumFileSize else { throw LevelDBError.unreadable("file too large") }
            // Not memory mapped: a mapped file truncated by the browser would crash the app.
            return [UInt8](try Data(contentsOf: file))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        } catch let error as LevelDBError {
            throw error
        } catch {
            throw LevelDBError.unreadable("file cannot be read")
        }
    }
}
