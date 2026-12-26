import Foundation
import Testing
@testable import AskChatsCore

@Suite struct PhoneExportParserTests {
    private typealias F = PhoneExportFixtures

    private func parse(_ text: String, known: [String] = []) -> PhoneExportTranscript {
        PhoneExportParser.parse(text, knownSenders: known)
    }

    private func one(_ body: String) -> PhoneExportLine {
        parse("26/12/2026, 10:00 - Ali: \(body)").lines[0]
    }

    @Test func iPhoneExport() {
        let result = parse(F.iPhone)
        #expect(result.participants == ["Omar Test", "Shop Owner"])
        #expect(result.titleHint == "Omar Test")
        #expect(result.lines.map(\.kind) == [.system, .text, .text, .image])
        #expect(result.lines[0].sender == nil)
        #expect(result.lines[1].time == ExportLocalTime(year: 2026, month: 12, day: 26, hour: 22, minute: 16, second: 0))
        #expect(result.lines[2].text == "two lines\nsecond line: still the same message")
        #expect(result.lines[3].attachment == "00000012-PHOTO-2026-12-26-22-18-00.jpg")
        #expect(result.dateOrder == .dayMonthYear && !result.isDateOrderAmbiguous)
    }

    @Test func androidExportWithCaption() {
        let result = parse(F.android)
        #expect(result.lines.map(\.kind) == [.system, .text, .text, .image])
        #expect(result.lines[1].time.second == nil && result.lines[1].time.hour == 22)
        #expect(result.lines[3].attachment == F.photoName)
        #expect(result.lines[3].text == "the receipt")
    }

    @Test func arabicExport() {
        let result = parse(F.arabic)
        #expect(result.participants == ["أحمد تجربة", "المحل"])
        #expect(result.lines.map(\.kind) == [.system, .image, .text, .deleted, .text])
        #expect(result.lines[1].attachment == "IMG-20261226-WA0002.jpg")
        #expect(result.lines[1].time.hour == 22)
        #expect(result.lines[2].isOmittedMedia && result.lines[2].time.hour == 0)
        #expect(result.lines[4].isEdited && result.lines[4].text == "تمام")
        #expect(result.dateOrder == .dayMonthYear)
    }

    @Test(arguments: [
        "26/12/2026, 22:15 - Ali: x", "26/12/26, 22:15 - Ali: x", "26.12.26, 22:15 - Ali: x", "26-12-2026 22:15 - Ali: x",
        "2026-12-26, 22:15 - Ali: x", "26/12/2026, 10:15 p. m. - Ali: x", "26/12/2026 à 22:15 - Ali: x",
        "[26.12.26, 22:15:00] Ali: x", "[12/26/26, 10:15:00 PM] Ali: x", "26/12/2026، 10:15 م - Ali: x",
        "۲۶/۱۲/۲۰۲۶, ۲۲:۱۵ - Ali: x", "[26/12/2026 10.15.00 p.m.] Ali: x",
    ])
    func headerForms(line: String) {
        let lines = parse(line).lines
        #expect(lines.count == 1 && lines[0].text == "x" && lines[0].sender == "Ali")
        #expect(lines.first?.time.month == 12 && lines.first?.time.day == 26 && lines.first?.time.hour == 22)
    }

    @Test func monthFirstIsFoundFromTheWholeFile() {
        let result = parse("1/2/26, 9:00 AM - Ali: a\n1/25/26, 9:00 AM - Ali: b")
        #expect(result.possibleDateOrders == [.monthDayYear])
        #expect(result.lines[0].time.month == 1 && result.lines[0].time.day == 2)
    }

    @Test func anOrderThatRunsBackwardsIsRejected() {
        let result = parse("1/11/26, 09:00 - Ali: a\n2/10/26, 09:00 - Ali: b\n3/9/26, 09:00 - Ali: c")
        #expect(result.possibleDateOrders == [.dayMonthYear] || result.possibleDateOrders == [.monthDayYear])
    }

    @Test func ambiguityIsReportedAndCanBeChosen() {
        let text = "3/4/26, 09:00 - Ali: a"
        let result = parse(text)
        #expect(result.isDateOrderAmbiguous && result.possibleDateOrders.count == 2)
        #expect(result.lines[0].time.month == 4)
        let other = PhoneExportParser.parse(text, dateOrder: .monthDayYear)
        #expect(other.lines[0].time.month == 3 && other.isDateOrderAmbiguous)
    }

    @Test func namesWithColons() {
        let text = "26/12/2026, 10:00 - Coach: Ali: note: bring shoes"
        #expect(parse(text).lines[0].sender == "Coach")
        let known = parse(text, known: ["Coach: Ali"]).lines[0]
        #expect(known.sender == "Coach: Ali" && known.text == "note: bring shoes")
    }

    @Test func systemLines() {
        let text = """
            26/12/2026, 10:00 - Ali changed the subject to "Plan: B"
            26/12/2026, 10:01 - Ali added Omar
            26/12/2026, 10:02 - Ali: I added the file
            """
        let lines = parse(text).lines
        #expect(lines.map(\.kind) == [.system, .system, .text])
        #expect(lines[0].sender == nil && lines[0].text == "Ali changed the subject to \"Plan: B\"")
    }

    @Test func pastedHeaderOfTheOtherStyleStaysInTheMessage() {
        let lines = parse("26/12/2026, 10:00 - Ali: look\n[1/1/26, 10:00:00] Sam: old").lines
        #expect(lines.count == 1 && lines[0].text?.contains("Sam: old") == true)
    }

    @Test func deletedEditedAndOmitted() {
        #expect(one("This message was deleted").kind == .deleted)
        #expect(one("You deleted this message.").kind == .deleted)
        let edited = one("new words <This message was edited>")
        #expect(edited.isEdited && edited.text == "new words")
        #expect(one("<Media omitted>").isOmittedMedia)
        #expect(one("\(F.lrm)image omitted").kind == .image)
        #expect(one("\(F.lrm)sticker omitted").kind == .sticker)
        let captioned = one("see this \(F.lrm)video omitted")
        #expect(captioned.kind == .video && captioned.text == "see this")
        #expect(one("I said image omitted").kind == .text)
    }

    @Test func attachmentForms() {
        #expect(one("IMG-1.jpg <\(F.lrm)attached>").attachment == "IMG-1.jpg")
        #expect(one("report.pdf • 2 pages \(F.lrm)<attached: 00000001-report.pdf>").text == nil)
        #expect(one("\(F.lrm)<adjunto: 00000002-AUDIO-2026-12-26-10-00-00.opus>").kind == .voice)
        #expect(one("a<b: c> d").attachment == nil)
        let two = parse("[26/12/2026, 10:00:00] Ali: both \(F.lrm)<attached: 1.jpg> \(F.lrm)<attached: 2.mp4>").lines
        #expect(two.map(\.attachment) == ["1.jpg", "2.mp4"])
        #expect(two.map(\.text) == ["both", nil])
    }

    @Test func pollsContactsLocationsAndCalls() {
        let poll = one("\(F.lrm)POLL:\nWhen?\n\(F.lrm)OPTION: Monday (2 votes)\n\(F.lrm)OPTION: Friday (0 votes)")
        #expect(poll.kind == .poll && poll.text == "When?\n• Monday\n• Friday")
        #expect(one("Omar.vcf (file attached)").kind == .contact)
        #expect(one("\(F.lrm)Contact card omitted").kind == .contact)
        let place = one("location: https://maps.google.com/?q=30.05,31.25")
        #expect(place.kind == .location && place.text == "30.05, 31.25")
        let named = one("\(F.lrm)Gym: https://maps.google.com/?q=30.05,31.25")
        #expect(named.kind == .location && named.text == "Gym\n30.05, 31.25")
        #expect(one("see https://maps.google.com/?q=30.05,31.25").kind == .text)
        #expect(one("\(F.lrm)Missed voice call").kind == .call)
        #expect(one("\(F.lrm)Voice call, 5 min").text == "Voice call, 5 min")
        #expect(one("video call tomorrow?").kind == .text)
    }

    @Test(arguments: [
        ("IMG-20261226-WA0001.jpg", MessageKind.image, "image/jpeg"), ("VID-20261226-WA0001.mp4", .video, "video/mp4"),
        ("PTT-20261226-WA0001.opus", .voice, "audio/ogg"), ("AUD-20261226-WA0001.m4a", .audio, "audio/mp4"),
        ("STK-20261226-WA0001.webp", .sticker, "image/webp"), ("00000003-GIF-2026-12-26-10-00-00.mp4", .gif, "video/mp4"),
        ("DOC-20261226-WA0001.pdf", .document, "application/pdf"), ("price list.pdf", .document, "application/pdf"),
    ])
    func kindAndTypeFromTheName(name: String, kind: MessageKind, mime: String) {
        #expect(ExportMedia.kind(of: name) == kind)
        #expect(ExportMedia.mimeType(of: name) == mime)
    }

    @Test func nothingThatIsNotAnExport() {
        #expect(parse("just a note\nwith two lines").lines.isEmpty)
        #expect(parse("99/99/2026, 10:00 - Ali: x").lines.isEmpty)
        #expect(parse("").lines.isEmpty)
    }
}
