import Foundation
import GRDB

/// What one reading of new pictures did.
public struct PictureReadingResult: Codable, Sendable, Hashable {
    /// Pictures recorded as read in this run, with or without words.
    public var read = 0
    public var withWords = 0
    /// Files that are not usable pictures. They are recorded as read, so they are not tried again.
    public var unreadable = 0
    /// Pictures whose file is missing or that could not be read this time. They are tried again next time.
    public var skipped = 0
    public var languages: [String] = []
    /// `false` means this Mac reads Latin letters only, so Arabic receipts are missed.
    public var readsArabic: Bool { languages.contains { $0.hasPrefix("ar") } }

    public init(read: Int = 0, withWords: Int = 0, unreadable: Int = 0, skipped: Int = 0, languages: [String] = []) {
        self.read = read; self.withWords = withWords; self.unreadable = unreadable
        self.skipped = skipped; self.languages = languages
    }
}

/// Reads the words in archived pictures on this Mac, newest first.
public struct PictureReader: Sendable {
    private let store: ArchiveStore
    private let media: MediaFolder
    private let recognizer: any TextRecognizing

    /// Vision blocks its thread for a long time, so it gets its own, away from the main and shared ones.
    private static let queue = DispatchQueue(label: "askchats.picture-reader", qos: .utility)
    /// This many failures in a row mean the reader itself is broken, not the pictures.
    private static let failureLimit = 5
    private static let largestBatch = 200

    public init(store: ArchiveStore, media: MediaFolder, recognizer: any TextRecognizing = VisionTextRecognizer()) {
        self.store = store; self.media = media; self.recognizer = recognizer
    }

    /// Stops between two pictures when the task is cancelled; what was read stays saved.
    /// `onProgress` gets the number of pictures recorded so far.
    public func readNew(
        batchSize: Int = 20, limit: Int? = nil, onProgress: (@Sendable (Int) -> Void)? = nil
    ) async throws -> PictureReadingResult {
        var result = PictureReadingResult(languages: recognizer.languages)
        var skipped: Set<Int64> = []
        var failuresInARow = 0
        while limit.map({ result.read < $0 }) ?? true {
            try Task.checkCancellation()
            // Skipped pictures stay unread, so ask for enough to get past them.
            let wanted = min(max(batchSize, 1), Self.largestBatch, limit.map { $0 - result.read } ?? .max)
            let batch = try store.picturesToRead(limit: skipped.count + wanted).filter { !skipped.contains($0.id) }
            if batch.isEmpty { break }
            for picture in batch.prefix(wanted) {
                try Task.checkCancellation()
                guard let file = media.url(for: picture.path) else {
                    skipped.insert(picture.id)
                    continue
                }
                var words = ""
                do {
                    words = try await recognise(file)
                    failuresInARow = 0
                } catch PictureError.unreadable {
                    result.unreadable += 1
                } catch {
                    skipped.insert(picture.id)
                    failuresInARow += 1
                    if failuresInARow >= Self.failureLimit { throw PictureError.readerFailed }
                    continue
                }
                try save(words, for: picture.id)
                result.read += 1
                if !words.isEmpty { result.withWords += 1 }
                onProgress?(result.read)
            }
        }
        result.skipped = skipped.count
        return result
    }

    private func save(_ words: String, for id: Int64) throws {
        do {
            try store.savePictureText(id, text: words)
        } catch let error as DatabaseError where error.resultCode == .SQLITE_CONSTRAINT {
            // The message went away while its picture was being read; there is nothing to keep.
        }
    }

    private func recognise(_ file: URL) async throws -> String {
        let recognizer = recognizer
        return try await withCheckedThrowingContinuation { continuation in
            Self.queue.async {
                continuation.resume(with: Result { try autoreleasepool { try recognizer.text(in: file) } })
            }
        }
    }
}
