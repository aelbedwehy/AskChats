import Foundation

/// Finds the numbers in a receipt or message that can be the money moved.
enum PaymentAmounts {
    struct Candidate {
        var value: Decimal
        /// `nil` when no currency is written next to the number.
        var currency: String?
        /// How strongly the surroundings say this is the amount.
        var score: Int
        var line: Int
        var range: Range<String.Index>
        /// The line the range belongs to, with phone numbers and dates blanked out.
        var context: String
    }

    private static let currencyWords =
        #"egp|egyptian pounds?|l\.e\.?|le|pounds?|geneh|gneh|genih|gnih|ginih|جنيهات|جنيها|جنيه|ج\.م\.?|ج\. م\.?|ج|\$|usd|dollars?|دولار|sar|ريال|aed|درهم|eur|euros?|يورو"#
    private static let currencyAfter = Pattern(#"^ ?(?:\.00 ?)?("# + currencyWords + #")(?![\p{L}])"#)
    private static let currencyBefore = Pattern(#"(?<![\p{L}])("# + currencyWords + #")\.? ?[:\-]? ?$"#)
    private static let currencyAlone = Pattern(#"^("# + currencyWords + #")\.?$"#)

    /// Arabic writes "the", "with" and "and" onto the number: "ال500", "بـ500" (the stretch mark is already gone).
    private static let number = Pattern(
        #"(?<![\d.,+])(?:(?<!\p{L})|(?<=(?<![\p{L}\d])(?:[وف]|[وف]?(?:ال|بال|ب|لل|ل))))\d+(?:[.,]\d+)*(?!\d)"#)
    private static let amountLabel = Pattern(
        #"amount|total|you sent|you paid|\bsent\b|\bpaid\b|transferred|المبلغ|مبلغ|قيمه|اجمالي|تحويل|حولت|دفعت|بعت|[7h]aw+[ae]*lt|dafa?3"#)
    private static let notAmountBefore = Pattern(
        #"(?:\bfees?|\bbalance|\bcharges?|رسوم|مصاريف|عموله|رصيد\p{L}*)(?: \p{L}+){0,2} ?[:\-]? ?(?:egp |جنيه )?$"#)

    /// Things made of digits that are never money, removed before looking. An open-ended run is only tried from
    /// its start, or a long run of one character takes quadratic time.
    private static let noise: [Pattern] = [
        Pattern(#"(?<![\w.\-])[\w.\-]+@[\w.\-]+"#),
        Pattern(#"(?<!\d)(?:\+ ?|00)?2?[ \-]?01[0125](?:[ \-]?\d){8}(?!\d)"#),
        Pattern(#"\+\d(?:[ \-]?\d){7,}"#),
        Pattern(#"(?<!\d)\d{1,4}[/\-]\d{1,2}[/\-]\d{1,4}(?!\d)"#),
        Pattern(#"\d{1,2}:\d{2}(?::\d{2})?"#),
        Pattern(#"\d{1,2} ?(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?,? ?\d{4}"#),
        Pattern(#"(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.? \d{1,2},? \d{4}"#),
        Pattern(#"\d{1,2} (?:يناير|فبراير|مارس|ابريل|مايو|يونيو|يوليو|اغسطس|سبتمبر|اكتوبر|نوفمبر|ديسمبر),? \d{4}"#),
        Pattern(#"(?<![\d.])\d+(?:\.\d+)? ?%"#),
        Pattern(#"(?<![*x•#])[*x•#]{2,} ?\d+"#),
    ]

    /// The candidates of every line; fee and balance figures are left out.
    static func find(_ lines: [String]) -> [Candidate] {
        let clean = lines.map { line in noise.reduce(line) { $1.removing(from: $0) } }
        return clean.indices.flatMap { index in candidates(clean, index) }
    }

    private static func candidates(_ lines: [String], _ index: Int) -> [Candidate] {
        let line = lines[index]
        let previous = index > 0 ? lines[index - 1] : ""
        let next = index + 1 < lines.count ? lines[index + 1] : ""
        return number.all(in: line).compactMap { match in
            guard let value = value(of: String(line[match.range])) else { return nil }
            let head = String(line[..<match.range.lowerBound]), tail = String(line[match.range.upperBound...])
            // A figure under a "Fees" or "Balance" heading belongs to that heading.
            if notAmountBefore.matches(head.isEmpty ? previous : head) { return nil }
            var written = currencyAfter.first(in: tail)?[1] ?? currencyBefore.first(in: head)?[1]
            if written == nil, head.isEmpty, tail.isEmpty {
                written = currencyAlone.first(in: next)?[1] ?? currencyAlone.first(in: previous)?[1]
            }
            var score = written == nil ? 0 : 4
            if amountLabel.matches(head) { score += 3 }
            if head.isEmpty, amountLabel.matches(previous), !previous.contains(where: \.isNumber) { score += 3 }
            return Candidate(
                value: value, currency: written.map(code), score: score, line: index, range: match.range, context: line)
        }
    }

    private static func code(_ word: String) -> String {
        switch word {
        case "$", "usd", "dollar", "dollars", "دولار": "USD"
        case "sar", "ريال": "SAR"
        case "aed", "درهم": "AED"
        case "eur", "euro", "euros", "يورو": "EUR"
        default: "EGP"
        }
    }

    /// Reads "1,500.50", "1.500,50", "1500" and "500,5". Phone and reference numbers give `nil`.
    static func value(of text: String) -> Decimal? {
        let groups = text.split(whereSeparator: { $0 == "." || $0 == "," }).map(String.init)
        let marks = text.filter { $0 == "." || $0 == "," }
        guard let first = groups.first, groups.count == marks.count + 1 else { return nil }
        // Leading zeros and very long runs are identifiers.
        if first.count > 1, first.hasPrefix("0") { return nil }
        var whole = groups, fraction = ""
        if let last = marks.last, let tail = groups.last, tail.count != 3 {
            // Anything but three digits after the last mark is a fraction, and that mark is used only once.
            guard tail.count <= 2, marks.dropLast().allSatisfy({ $0 != last }) else { return nil }
            fraction = tail
            whole.removeLast()
        }
        if whole.count > 1 {
            guard first.count <= 3, whole.dropFirst().allSatisfy({ $0.count == 3 }) else { return nil }
        }
        let digits = whole.joined()
        guard digits.count <= 8, let result = Decimal(string: fraction.isEmpty ? digits : "\(digits).\(fraction)",
                                                     locale: Locale(identifier: "en_US_POSIX")), result > 0 else { return nil }
        return result
    }
}
