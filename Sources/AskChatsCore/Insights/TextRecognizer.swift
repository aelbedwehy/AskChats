import CoreGraphics
import Foundation
import ImageIO
import Vision

/// Reads the words in one picture file. A protocol so that tests need no Vision.
public protocol TextRecognizing: Sendable {
    /// The languages this reader uses on this Mac, such as `ar-SA` and `en-US`.
    var languages: [String] { get }
    /// Lines of words from top to bottom; empty when there are none.
    /// Throws `PictureError.unreadable` when the file is not a usable picture.
    func text(in file: URL) throws -> String
}

public enum PictureError: Error, Equatable, LocalizedError {
    case unreadable
    case readerFailed

    public var errorDescription: String? {
        switch self {
        case .unreadable: "This file is not a picture that can be read."
        case .readerFailed: "This Mac could not read words in pictures. Restart the Mac, then try again."
        }
    }
}

/// Apple's on-device text recognition. Nothing leaves the Mac.
public struct VisionTextRecognizer: TextRecognizing {
    public let languages: [String]
    private let maximumPixels: Int

    private static let maximumBytes = 50 * 1024 * 1024
    private static let maximumSourcePixels = 100_000_000
    private static let smallestSide = 16

    /// `maximumPixels` bounds the longer side of the picture given to Vision.
    public init(maximumPixels: Int = 3_000) {
        self.maximumPixels = maximumPixels
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Without the list, English is the one language every version has.
        let supported = (try? request.supportedRecognitionLanguages()) ?? []
        languages = (supported.contains("ar-SA") ? ["ar-SA"] : []) + ["en-US"]
    }

    public func text(in file: URL) throws -> String {
        let image = try load(file)
        guard min(image.width, image.height) >= Self.smallestSide else { return "" }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = languages
        // Correction "fixes" reference numbers and names into words.
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let pieces = (request.results ?? []).compactMap { observation in
            observation.topCandidates(1).first.map { PictureLayout.Piece(text: $0.string, box: observation.boundingBox) }
        }
        return PictureLayout.text(pieces)
    }

    /// Decodes at a bounded size, so a huge picture cannot use up the memory.
    private func load(_ file: URL) throws -> CGImage {
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard size > 0, size <= Self.maximumBytes,
              let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= Self.maximumSourcePixels / height else { throw PictureError.unreadable }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixels,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw PictureError.unreadable
        }
        return image
    }
}

/// Puts the pieces Vision finds back into rows, so a label and its value stay on one line.
enum PictureLayout {
    struct Piece {
        var text: String
        /// Vision's box: origin at the bottom left, sizes from 0 to 1.
        var box: CGRect
    }

    static func text(_ pieces: [Piece]) -> String {
        var rows: [[Piece]] = []
        for piece in pieces.sorted(by: { $0.box.midY > $1.box.midY }) {
            if let first = rows.last?.first,
               abs(first.box.midY - piece.box.midY) < min(first.box.height, piece.box.height) / 2 {
                rows[rows.count - 1].append(piece)
            } else {
                rows.append([piece])
            }
        }
        return rows.map(line).joined(separator: "\n")
    }

    /// An Arabic row is read from the right.
    private static func line(_ row: [Piece]) -> String {
        let isArabic = row.contains { piece in piece.text.unicodeScalars.contains { (0x0621...0x064A).contains($0.value) } }
        let ordered = row.sorted { isArabic ? $0.box.midX > $1.box.midX : $0.box.midX < $1.box.midX }
        return ordered.map(\.text).joined(separator: " ")
    }
}
