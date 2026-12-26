import OldNumberCore

enum DemoShopChats {
    static var people: [DemoChatSeed] {
        [
            chat("201000000011@c.us", "Mariam Adel", [
                .from("Mariam", 2_900, "Hi! Can you print 200 wedding invitations by next week?"),
                .me(2_890, "Sure. Send me the design and the paper you like."),
                .from("Mariam", 45, "ممكن ناخد الورق المطفي؟ وكام التكلفة لو زودنا ٥٠ كارت؟"),
            ]),
            chat("201000000012@c.us", "Hassan Paper Supplies", [
                .me(5_000, "محتاجين ٢٠ رزمة A4 و ٥ كوشيه"),
                .from("Hassan", 4_990, "تمام، التوصيل يوم السبت"),
                .from("Hassan", 250, "The new price starts Sunday. السعر الجديد ٢١٥ للرزمة."),
            ]),
            chat("201000000013@c.us", "Eng. Abdelrahman Mostafa El-Sayed — Al Nour Stationery & School Supplies, Branch 2 (wholesale orders only)", [
                .from("Abdelrahman", 6_000, "We need the same notebooks as last term, but with the new logo."),
                .me(5_900, "Noted. I will prepare a sample."),
            ]),
            chat("201000000014@c.us", "أ. سلمى من مدرسة المستقبل للغات", [
                .from("سلمى", 8_000, "بعد إذنك محتاجين شهادات تقدير للأولاد قبل حفلة آخر السنة"),
                .me(7_900, "أكيد، ابعتي الأسامي في ملف إكسل"),
                .from("سلمى", 7_800, "🌷"),
            ]),
        ]
    }

    static var others: [DemoChatSeed] {
        [
            chat("shopfloor@g.us", "Shop floor — day shift", kind: .group, [
                .from("Tarek", 1_500, "الماكينة الكبيرة محتاجة صيانة"),
                .from("Nada", 1_480, "Booked the technician for Monday 10am."),
                .me(1_470, "شكرًا يا ندى"),
            ]),
            chat("printtips@newsletter", "Print Tips Weekly", kind: .channel, [
                .from("Print Tips Weekly", 12_000, "Tip: keep 3mm bleed on every side before sending a file to print.").forwarded,
            ]),
            chat("offers@broadcast", "Ramadan offers list", kind: .broadcast, [
                .me(20_000, "رمضان كريم 🌙 خصم ١٥٪ على الإمساكيات والبانرات لحد آخر الأسبوع"),
            ]),
        ]
    }

    private static func chat(_ id: String, _ name: String, kind: ChatKind = .person, _ lines: [DemoLine]) -> DemoChatSeed {
        DemoChatSeed(chat: Chat(id: id, kind: kind, name: name), lines: lines)
    }
}
