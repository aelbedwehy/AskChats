import OldNumberCore

/// Invented filler for long chats. The seed makes every launch produce the same history.
struct DemoHistory {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    private static let phrases = [
        "صباح الفل", "تمام يا باشا", "الأوردر وصل؟", "لسه في المطبعة", "هنخلص على بكرة إن شاء الله",
        "محتاجين حبر أسود تاني", "العميل دفع العربون", "ابعتلي المقاس بالظبط", "الفاتورة اتبعتت",
        "Can you confirm the quantity?", "The banner is ready for pickup.", "Payment received, thank you.",
        "I will call them after lunch.", "Please use the new price list.", "Delivery moved to Sunday.",
        "ورق الكوشيه خلص من عند المورد", "okay 👍", "مستنيين الموافقة على التصميم", "👍",
        "The client wants two more copies of the menu design, same size as before.",
    ]

    private mutating func next(_ bound: Int) -> Int {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int((state >> 33) % UInt64(bound))
    }

    /// `count` messages in reading order, the last one `endMinutesAgo` in the past.
    mutating func lines(count: Int, endMinutesAgo: Int, people: [String]) -> [DemoLine] {
        var minutesAgo = endMinutesAgo
        var result: [DemoLine] = []
        result.reserveCapacity(count)
        for _ in 0..<count {
            let text = Self.phrases[next(Self.phrases.count)]
            let speaker = next(people.count + 1)
            let sender = speaker < people.count ? people[speaker] : nil
            result.append(DemoLine(sender: sender, minutesAgo: minutesAgo, text: text))
            minutesAgo += next(30) == 0 ? 600 + next(900) : 1 + next(40)
        }
        return result.reversed()
    }
}
