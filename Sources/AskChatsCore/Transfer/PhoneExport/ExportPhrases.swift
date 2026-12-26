import Foundation

/// Every fixed wording an export can contain, English and Arabic first. All lower case.
///
/// WhatsApp does not publish these; a language missing here still imports, as ordinary text.
enum ExportPhrases {
    /// The label of an iPhone attachment: `<attached: file>`.
    static let attachedLabels: Set<String> = [
        "attached", "مرفق", "ملف مرفق", "الملف مرفق", "adjunto", "allegato", "anexado", "anhang", "pièce jointe", "bijlage",
    ]

    /// The note after an Android attachment: `file (file attached)`.
    static let attachedNotes: Set<String> = [
        "file attached", "الملف مرفق", "ملف مرفق", "file allegato", "archivo adjunto", "arquivo anexado",
        "datei angehängt", "fichier joint",
    ]

    /// Some file was left out, without saying which kind. Written with angle brackets.
    static let omittedMedia: Set<String> = [
        "<media omitted>", "<تم استبعاد الوسائط>", "<الوسائط غير مضمنة>", "<média omis>", "<médias omis>",
        "<multimedia omitido>", "<medien ausgeschlossen>", "<media omessi>", "<mídia oculta>", "<arquivo de mídia oculto>",
    ]

    /// A file of a known kind was left out. Looked up without angle brackets.
    static let omittedKinds: [String: MessageKind] = [
        "image omitted": .image, "video omitted": .video, "video note omitted": .video, "audio omitted": .voice,
        "sticker omitted": .sticker, "gif omitted": .gif, "document omitted": .document,
        "contact card omitted": .contact,
        "تم استبعاد الصورة": .image, "تم استبعاد الفيديو": .video, "تم استبعاد المقطع الصوتي": .voice,
        "تم استبعاد الملصق": .sticker, "تم استبعاد المستند": .document, "تم استبعاد بطاقة جهة الاتصال": .contact,
    ]

    static let deleted: Set<String> = [
        "this message was deleted", "you deleted this message", "this message was deleted by an admin",
        "تم حذف هذه الرسالة", "حذفت هذه الرسالة", "لقد حذفت هذه الرسالة", "أنت حذفت هذه الرسالة",
    ]

    static let edited = ["<this message was edited>", "<تم تعديل هذه الرسالة>", "<تم تعديل الرسالة>"]

    static let pollTitles: Set<String> = ["poll:", "استطلاع:", "استطلاع الرأي:"]
    static let pollOptions = ["option:", "خيار:", "الخيار:"]

    static let locationLabels = ["location:", "live location:", "الموقع:"]
    static let liveLocation: Set<String> = ["live location shared", "تمت مشاركة الموقع المباشر"]

    static let missedCalls = [
        "missed voice call", "missed video call", "missed group voice call", "missed group video call",
        "مكالمة صوتية فائتة", "مكالمة فيديو فائتة",
    ]
    /// Ordinary words too, so they count only where the phone marked them as its own.
    static let calls = ["voice call", "video call", "مكالمة صوتية", "مكالمة فيديو"]

    /// Parts of WhatsApp's own notes. Used only for lines without a sender or marked as WhatsApp's.
    static let systemNotes = [
        "end-to-end encrypted", "مشفرة تمام", "مشفّرة تمام", "التشفير التام", "created group", "created this group",
        "changed the subject", "changed the group", "changed this group", "added", "removed", " left", "joined",
        "security code", "disappearing messages", "changed their phone number", "is a contact", "pinned a message",
        "blocked this", "you're now an admin", "أنشأ", "أضاف", "غادر", "أزال", "غيّر", "انضم", "رمز الأمان",
        "ذاتية الاختفاء", "رقم هاتف", "جهة اتصال", "ثبّت", "حظر",
    ]

    /// Notes that quote a name or subject, which may itself hold `: `.
    static let quotingNotes = [
        "changed the subject", "changed the group name", "changed the group description", "created group",
        "غيّر الموضوع", "غيّر اسم المجموعة", "أنشأ المجموعة", "أنشأ مجموعة",
    ]

    /// What comes before the chat's name in the file name of an export.
    static let fileNamePrefixes = [
        "whatsapp chat with ", "whatsapp chat - ", "whatsapp chat – ", "دردشة واتساب مع ", "محادثة واتساب مع ",
        "whatsapp-chat mit ", "chat de whatsapp con ", "conversa do whatsapp com ", "discussion whatsapp avec ",
        "chat whatsapp con ",
    ]
}
