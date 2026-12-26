/// Names and phone numbers for addresses, including the hidden `@lid` identities.
struct ContactDirectory {
    private(set) var contacts: [Contact] = []
    private var names: [String: String] = [:]
    private var phonesByLid: [String: String] = [:]

    init(rows: [JSONObject]) {
        for row in rows {
            guard let rawID = row.string("id") else { continue }
            let id = WhatsAppID.normalized(rawID)
            let phone = WhatsAppID.phone(id) ?? row.string("phoneNumber").map(WhatsAppID.user)
            let name = ["name", "verifiedName", "pushname", "shortName"].lazy.compactMap { row.string($0) }.first
            contacts.append(Contact(id: id, phone: phone, name: name))
            if let name { names[id] = name }
            if id.hasSuffix("@lid"), let phone { phonesByLid[id] = "\(phone)@c.us" }
        }
    }

    /// The phone address of a `@lid` identity when it is known, so one person has one chat.
    func canonical(_ jid: String) -> String {
        let id = WhatsAppID.normalized(jid)
        return phonesByLid[id] ?? id
    }

    /// The saved name, under either of the person's identities.
    func name(_ jid: String) -> String? {
        let original = WhatsAppID.normalized(jid)
        return names[canonical(original)] ?? names[original]
    }

    /// A name to show: the saved one, else the number, else `nil`.
    func displayName(_ jid: String) -> String? { name(jid) ?? WhatsAppID.phone(canonical(jid)) }
}
