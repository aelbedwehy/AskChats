import OldNumberCore

/// The newest messages of the delivery group: one of every kind and state.
enum DemoShowcase {
    static let people = ["Youssef", "Nada", "Omar Fathy"]

    static var lines: [DemoLine] { yesterday + thisMorning + rightNow }

    private static var yesterday: [DemoLine] {
        [
            DemoLine(sender: "Youssef", minutesAgo: 1620, text: "Youssef added Nada").kind(.system),
            .from("Youssef", 1600, "صباح الخير يا جماعة، أوردر مدرسة النور جاهز للتسليم"),
            .from("Youssef", 1599, "٤٠٠ كشكول + ٢٥ بانر، والفاتورة مع أوردر التسليم"),
            .me(1590, "Great. Who is taking the Nasr City run?"),
            .from("Omar Fathy", 1585, "أنا هاخده بعد الضهر إن شاء الله").quoting(1).reacted("👍", "👍", "❤️"),
            DemoLine(sender: "Nada", minutesAgo: 1560).kind(
                .document, media: MediaInfo(mimeType: "application/pdf", fileName: "Invoice 1042 - Al Nour School.pdf", byteCount: 184_320)),
            .from("Nada", 1559, "Here is the invoice. Please check the delivery fee before printing."),
            DemoLine(sender: nil, minutesAgo: 1550).kind(
                .voice, media: MediaInfo(mimeType: "audio/ogg", byteCount: 62_400, duration: 27)),
            .from("Omar Fathy", 1500, "العنوان: ١٢ شارع الطيران، الدور التاني").kind(.location),
            .from("Youssef", 1490, "أستاذ عادل - 201000000077").kind(.contact),
        ]
    }

    private static var thisMorning: [DemoLine] {
        [
            DemoLine(sender: "Nada", minutesAgo: 190, text: "Samples from the new matte paper").kind(
                .image, media: MediaInfo(mimeType: "image/jpeg", byteCount: 1_240_000)),
            .from("Nada", 188, "Honestly the colours came out much better than last week. The black is solid, the orange matches the client's logo, and there is no banding on the large areas. I would move the school order to this paper even if it costs a little more, because they are the ones who complained in September.\n\nالعيب الوحيد إنه بياخد وقت أطول عشان ينشف.").starred,
            .me(180, "تمام، اعتمدوا الورق ده للأوردرات الكبيرة").edited.reacted("👌"),
            .from("Youssef", 170, "🔥🔥"),
            DemoLine(sender: "Omar Fathy", minutesAgo: 160).kind(
                .video, media: MediaInfo(mimeType: "video/mp4", byteCount: 8_900_000, duration: 48)),
            .from("Omar Fathy", 150, "الرقم ده اللي اتصل بينا على الأوردر، متردوش عليه").deleted,
            .from("Youssef", 140, "Price list from the supplier, forwarded as is: A4 80g = 215 EGP / ream").forwarded,
            DemoLine(sender: "Nada", minutesAgo: 130, text: "نتغدى إيه النهارده؟ (كشري / فول / بيتزا)").kind(.poll),
            DemoLine(sender: "Youssef", minutesAgo: 125).kind(.sticker, media: MediaInfo(mimeType: "image/webp", byteCount: 41_000)),
        ]
    }

    private static var rightNow: [DemoLine] {
        [
            DemoLine(sender: nil, minutesAgo: 95, text: "Missed voice call").kind(.call),
            .from("Omar Fathy", 90, "آسف كنت سايق. I am downstairs now"),
            DemoLine(sender: "Omar Fathy", minutesAgo: 80).kind(.gif, media: MediaInfo(mimeType: "video/mp4", byteCount: 320_000, duration: 3)),
            DemoLine(sender: "Nada", minutesAgo: 70).kind(.audio, media: MediaInfo(mimeType: "audio/mpeg", fileName: "radio-ad-draft.mp3", byteCount: 2_100_000, duration: 74)),
            DemoLine(sender: "Youssef", minutesAgo: 60).kind(.deleted).deleted,
            .from("Nada", 45, "Tracking link: https://example.com/orders/1042 — الأوردر خرج من المخزن").kind(.link),
            .from("Youssef", 30, "event_invite").kind(.unknown).with { $0.text = nil },
            .me(14, "Please send a photo of the signed receipt when you deliver 🙏"),
            .from("Omar Fathy", 6, "حاضر، أول ما أوصل هبعتها").quoting(1),
            .from("Omar Fathy", 3, "وصلت ✅").reacted("🎉", "❤️"),
        ]
    }
}
