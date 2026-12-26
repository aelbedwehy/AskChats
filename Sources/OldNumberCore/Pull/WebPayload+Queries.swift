/// The bodies `WebPayload.wrapped` runs.
extension WebPayload {
    /// Fails before anything is read if WhatsApp no longer has what the other queries use.
    static let preflight = #"""
        if (typeof require !== 'function') fail('missing', 'require');
        messageTable(); serialiser(); reactionTable();
        const db = await openDB();
        try {
          for (const name of ['message', 'contact', 'chat', 'group-metadata'])
            if (!db.objectStoreNames.contains(name)) fail('missing', name + ' store');
          const [key] = await p(db.transaction('message').objectStore('message').getAllKeys(null, 1));
          if (key !== undefined && !/^(true|false)_[^_]*@/.test(key)) fail('missing', 'the expected form of message ID');
        } finally { db.close() }
        return true;
        """#

    static func messageIDs(after: String?, count: Int) throws -> String {
        """
        const found = await page('message', \(try cursor(after)), \(count));
        return {rows: found.keys.map((key, i) => ({id: key, t: found.rows[i]?.t})), next: found.next};
        """
    }

    static let contactStore = "contact"
    static let chatStore = "chat"
    static let groupStore = "group-metadata"

    static func records(_ store: String, after: String?, count: Int) throws -> String {
        let fields = switch store {
        case contactStore: """
            id: w(r.id), phoneNumber: w(r.phoneNumber), name: r.name, verifiedName: r.verifiedName,
            pushname: r.pushname, shortName: r.shortName
            """
        case chatStore: "id: w(r.id), name: r.name, archive: !!r.archive"
        default: "id: w(r.id), subject: r.subject"
        }
        return """
            const found = await page(\(try literal(store)), \(try cursor(after)), \(count));
            return {rows: found.rows.map(r => ({\(fields)})), next: found.next};
            """
    }

    private static func cursor(_ after: String?) throws -> String {
        guard let after else { return "null" }
        return try literal(after)
    }

    static let reactions = #"""
        const all = await reactionTable().all();
        return {rows: all.map(x => ({msg: w(x.parentMsgKey), emoji: x.reactionText || '',
          sender: w(x.senderUserJid), ts: x.timestamp}))};
        """#

    static func messages(_ ids: [String]) throws -> String {
        "const ids = \(try literal(ids));\n" + messageBody
    }

    private static let messageBody = #"""
        const table = messageTable(), codec = serialiser();
        const media = new Set(['image', 'video', 'ptt', 'audio', 'sticker', 'document', 'ptv', 'gif', 'album']);
        const blob = s => typeof s === 'string' && (s.startsWith('/9j/') || s.startsWith('data:') ||
          (s.length > 256 && /^[A-Za-z0-9+\/=\r\n]+$/.test(s)));
        const text = s => typeof s === 'string' && !blob(s) ? s : undefined;
        const words = m => {
          if (media.has(m.type) || /location|vcard/.test(m.type)) return undefined;
          return m.type === 'chat' ? m.body : text(m.body);
        };
        const card = (name, v) => ({
          name: name || (/^FN[^:\r\n]*:(.*)$/m.exec(v || '') || [])[1]?.trim(),
          phones: [...String(v || '').matchAll(/^(?:item\d+\.)?TEL[^:\r\n]*:(.*)$/gm)].map(x => x[1].trim()) });
        const cards = m => m.type === 'vcard' ? [card(m.vcardFormattedName, m.body)]
          : m.type === 'multi_vcard' ? (m.vcardList || []).map(v => card(v.displayName, v.vcard)) : undefined;
        const quoted = q => q ? (words(q) || text(q.caption) || '[' + q.type + ']') : undefined;
        const pick = (id, m) => ({
          id, type: m.type, subtype: m.subtype, t: m.t, from: w(m.from), author: w(m.author),
          body: words(m), caption: text(m.caption), filename: m.filename, mimetype: m.mimetype,
          size: m.size, duration: m.duration, isGif: m.isGif || undefined,
          quotedId: m.quotedStanzaID, quotedText: quoted(m.quotedMsg), forwarded: m.isForwarded || undefined,
          starred: m.star || undefined, edited: m.latestEditMsgKey ? true : undefined,
          pollName: m.pollName, pollOptions: m.pollOptions?.length ? m.pollOptions.map(x => x.name) : undefined,
          lat: m.lat, lng: m.lng, loc: text(m.loc), url: m.matchedText || undefined, contacts: cards(m),
          callOutcome: m.callOutcome, callDuration: m.callDuration, isVideoCall: m.isVideoCall || undefined });
        const rows = await table.bulkGet(ids);
        return {rows: await Promise.all(ids.map(async (id, i) => {
          if (!rows[i]) return {id, gone: true};
          try { return pick(id, await codec.messageFromDbRow(rows[i])) }
          catch (e) { return {id, error: e.name} }
        }))};
        """#
}
