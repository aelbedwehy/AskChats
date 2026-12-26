import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import AskChatsCore

/// Draws lines of text on white, like a plain receipt screenshot.
private func drawInsightReceipt(_ lines: [String], to url: URL) throws {
    let width = 900, height = 90 * lines.count + 80
    let context = try #require(CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let font = CTFontCreateWithName("GeezaPro" as CFString, 42, nil)
    let black = CGColor(red: 0, green: 0, blue: 0, alpha: 1)
    for (index, text) in lines.enumerated() {
        let attributes = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: black] as CFDictionary
        let line = CTLineCreateWithAttributedString(try #require(CFAttributedStringCreate(nil, text as CFString, attributes)))
        context.textPosition = CGPoint(x: 60, y: CGFloat(height - 90 * (index + 1)))
        CTLineDraw(line, context)
    }
    let image = try #require(context.makeImage())
    let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    #expect(CGImageDestinationFinalize(destination))
}

private struct InsightFakeRecognizer: TextRecognizing {
    var languages = ["en-US"]
    var fails = false

    func text(in file: URL) throws -> String {
        if fails { throw CocoaError(.featureUnsupported) }
        let words = try String(contentsOf: file, encoding: .utf8)
        if words == "broken" { throw PictureError.unreadable }
        return words
    }
}

@Suite struct InsightPictureReaderTests {
    /// `files` maps a stanza to the file's content; `nil` leaves the file missing.
    private func store(_ files: [String: String?], in scratch: Scratch) throws -> (ArchiveStore, MediaFolder) {
        let store = try memoryStore()
        let media = MediaFolder(root: scratch.path("media"))
        let stanzas = files.keys.sorted()
        try insightMerge(store, stanzas.enumerated().map {
            insightMessage($0.element, insightCustomer, nil, Double($0.offset), kind: .image)
        })
        for stanza in stanzas {
            let path = "\(accountA.rawValue)/\(stanza).png"
            if let content = files[stanza] ?? nil { try scratch.write(content, to: "media/" + path) }
            try store.mediaSaved(try insightRow(store, stanza, insightCustomer), path: path)
        }
        return (store, media)
    }

    @Test func readsInBatchesAndRecordsBadFiles() async throws {
        let scratch = try Scratch()
        let (store, media) = try store(["a": "words", "b": "broken", "c": "", "d": nil, "e": "more"], in: scratch)
        let reader = PictureReader(store: store, media: media, recognizer: InsightFakeRecognizer())
        let result = try await reader.readNew(batchSize: 2)
        #expect(result == PictureReadingResult(read: 4, withWords: 2, unreadable: 1, skipped: 1, languages: ["en-US"]))
        #expect(!result.readsArabic)
        #expect(try store.picturesToRead(limit: 10).count == 1)
        #expect(try await reader.readNew().read == 0)
    }

    @Test func stopsAtTheLimitAndWhenCancelled() async throws {
        let scratch = try Scratch()
        let (store, media) = try store(["a": "1", "b": "2", "c": "3"], in: scratch)
        let reader = PictureReader(store: store, media: media, recognizer: InsightFakeRecognizer())
        #expect(try await reader.readNew(batchSize: 2, limit: 1).read == 1)
        let cancelled = Task {
            while !Task.isCancelled { await Task.yield() }
            return try await reader.readNew()
        }
        cancelled.cancel()
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        #expect(try store.picturesToRead(limit: 10).count == 2)
    }

    @Test func aBrokenReaderMarksNothingAsRead() async throws {
        let scratch = try Scratch()
        let files = Dictionary(uniqueKeysWithValues: (1...7).map { ("p\($0)", String?.some("x")) })
        let (store, media) = try store(files, in: scratch)
        let reader = PictureReader(store: store, media: media, recognizer: InsightFakeRecognizer(fails: true))
        await #expect(throws: PictureError.readerFailed) { try await reader.readNew() }
        #expect(try store.picturesToRead(limit: 10).count == 7)
    }

    @Test func visionReadsADrawnReceipt() async throws {
        let scratch = try Scratch()
        let (store, media) = try store(["shot": "placeholder"], in: scratch)
        let recognizer = VisionTextRecognizer()
        let arabic = recognizer.languages.contains("ar-SA")
        var lines = ["InstaPay", "Transaction Successful", "1,500 EGP", "Reference Number 412233445566"]
        if arabic { lines.append("تم التحويل بنجاح") }
        let file = scratch.path("media/\(accountA.rawValue)/shot.png")
        try drawInsightReceipt(lines, to: file)

        let result = try await PictureReader(store: store, media: media, recognizer: recognizer).readNew()
        #expect(result.read == 1 && result.withWords == 1)
        #expect(result.readsArabic == arabic)
        let words = try recognizer.text(in: file)
        if arabic { #expect(SearchText.normalize(words).contains("تم التحويل"), "\(words)") }
        let payment = try #require(try Payments.find(store).payments.first?.payment)
        #expect(payment.amount == 1500)
        #expect(payment.provider == .instaPay)
        #expect(payment.reference == "412233445566")
        #expect(payment.confidence == .high)
    }

    @Test func visionRefusesWhatIsNotAPicture() throws {
        let scratch = try Scratch()
        let file = try scratch.write("not a picture", to: "x.png")
        #expect(throws: PictureError.unreadable) { try VisionTextRecognizer().text(in: file) }
    }

    @Test func piecesOfOneRowStayOnOneLine() {
        func piece(_ text: String, x: Double, y: Double) -> PictureLayout.Piece {
            PictureLayout.Piece(text: text, box: CGRect(x: x, y: y, width: 0.2, height: 0.04))
        }
        let text = PictureLayout.text([
            piece("500 EGP", x: 0.6, y: 0.701), piece("Amount", x: 0.1, y: 0.7),
            piece("المبلغ", x: 0.6, y: 0.5), piece("٥٠٠", x: 0.1, y: 0.5),
        ])
        #expect(text == "Amount 500 EGP\nالمبلغ ٥٠٠")
    }
}
