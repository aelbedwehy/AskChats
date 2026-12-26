import Foundation

/// Creates files only their owner can read, and never replaces one that exists.
enum NewFile {
    private static let attempts = 1_000

    static func write(_ data: Data, to url: URL) throws -> URL {
        let folder = url.deletingLastPathComponent()
        let ending = url.pathExtension.isEmpty ? "" : "." + url.pathExtension
        let stem = url.deletingPathExtension().lastPathComponent
        for attempt in 1...attempts {
            let target = attempt == 1 ? url : folder.appendingPathComponent("\(stem) \(attempt)\(ending)")
            // O_EXCL also refuses a link, so nothing can redirect the write.
            let descriptor = open(target.path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
            if descriptor < 0 {
                if errno == EEXIST { continue }
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
            let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
            do {
                try handle.write(contentsOf: data)
                try handle.close()
            } catch {
                // A half-written table must not stay behind; the write error is the one worth reporting.
                try? FileManager.default.removeItem(at: target)
                throw error
            }
            return target
        }
        throw CocoaError(.fileWriteFileExists, userInfo: [NSFilePathErrorKey: url.path])
    }
}
