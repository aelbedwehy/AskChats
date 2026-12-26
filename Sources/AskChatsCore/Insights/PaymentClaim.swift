import Foundation

/// Finds "I have paid" in a written message, and tells it apart from questions, requests and plans.
enum PaymentClaim {
    struct Claim {
        /// The sentence that holds the claim.
        var sentence: String
        /// Where the claiming words end inside the sentence.
        var end: String.Index
        var start: String.Index
        /// `false` for words such as "sent", which are also about pictures and files.
        var isAboutMoney: Bool
    }

    private static let money = Pattern(
        #"(?<![\p{L}\d])(?:[وف])?(?:حولت|حولنا|دفعت|دفعنا|تم التحويل|تم تحويل|اتحول)\p{L}*"#
        + #"|\b(?:i(?: have|'ve)?(?: just)? (?:transferred|paid)|just (?:transferred|paid)|transferred|paid)\b"#
        + #"|\b(?:[7h]aw+[ae]*lt|[7h]wlt|[7h]awalt|dafa?3t|df3t)[a-z0-9]*"#)
    private static let general = Pattern(
        #"(?<![\p{L}\d])(?:[وف])?(?:بعت|بعتلك|بعتلكم|بعتله|بعتلها|بعتنا|بعتت|بعتنالك)(?![\p{L}])"#
        + #"|\b(?:sent|ba3att?(?:lak|lek|lik|lko)?)\b"#)

    /// Words just before the claim that turn it into a question, a condition, a denial or a plan.
    private static let turnedAround = Pattern(
        #"(?:^|[ ,،])(?:لو|لما|اذا|هل|مش|ما|لسه|لم|ممكن|محتاج|عايز|عاوز|لازم|ياريت|انت|انتي|انتو|حضرتك|امتي|كنت هكون|if|once|when|not|never|haven't|didn't|did you|have you|will|lw|law|lama|mesh|msh|lesa|lessa)(?: [\p{L}']+)? $"#)
    private static let asking = Pattern(#"[?؟]|(?:^| )(?:كام|ولا لا|ولا لسه|wala la2?)(?: |$)|^(?:هل|did|have|has|can|could) "#)
    private static let sentenceEnd = Pattern(#"(?<=[!?؟])|(?<=\.) |\n"#)

    static func find(_ folded: String) -> Claim? {
        for sentence in sentences(folded) {
            let strong = money.first(in: sentence)
            guard let match = strong ?? general.first(in: sentence) else { continue }
            if asking.matches(sentence) || turnedAround.matches(String(sentence[..<match.range.lowerBound])) { continue }
            // Egyptian negation ends the verb with "sh": "حولتش".
            if sentence[match.range].hasSuffix("ش") { continue }
            return Claim(sentence: sentence, end: match.range.upperBound, start: match.range.lowerBound,
                         isAboutMoney: strong != nil)
        }
        return nil
    }

    private static func sentences(_ text: String) -> [String] {
        var result: [String] = []
        var start = text.startIndex
        for match in sentenceEnd.all(in: text) where match.range.lowerBound >= start {
            result.append(String(text[start..<match.range.lowerBound]))
            start = match.range.upperBound
        }
        result.append(String(text[start...]))
        return result.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}
