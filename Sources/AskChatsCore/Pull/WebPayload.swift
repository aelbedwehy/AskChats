import Foundation

/// The JavaScript run inside WhatsApp Web. It only reads: IndexedDB transactions are read-only and
/// only the fields listed here leave the page, so keys, tokens and thumbnails never do.
enum WebPayload {
    /// The signed-in number's digits. Works beside the page: Local Storage is shared with it.
    static let numberProbe = """
        String(localStorage.getItem('last-wid-md') || localStorage.getItem('last-wid') || '')\
        .replace(/^"/, '').split(/[@:."]/)[0]
        """

    /// Wraps `body` (the statements of an async function returning a value) so that it checks the
    /// number first and leaves its answer in `attribute`, which removes itself if nobody collects it.
    static func wrapped(_ body: String, attribute: String, account: AccountID) throws -> String {
        """
        void((async () => {
        \(helpers)
        let out;
        try {
          const mine = \(numberProbe);
          out = mine !== \(try literal(account.rawValue)) ? {error: 'account', found: mine}
            : {ok: await (async () => {
        \(body)
          })()};
        } catch (e) {
          out = {error: e.askc || 'failed', detail: String(e.what || e.name)};
        }
        const name = \(try literal(attribute));
        document.documentElement.setAttribute(name, clean(out));
        setTimeout(() => document.documentElement.removeAttribute(name), 120000);
        })())
        """
    }

    static func read(attribute: String) throws -> String {
        "document.documentElement.getAttribute(\(try literal(attribute))) || ''"
    }

    static func remove(attribute: String) throws -> String {
        "document.documentElement.removeAttribute(\(try literal(attribute))); ''"
    }

    /// A value written as JavaScript source.
    static func literal(_ value: Any) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }

    static let helpers = #"""
        const p = r => new Promise((a, b) => { r.onsuccess = () => a(r.result); r.onerror = () => b(r.error) });
        const w = v => v == null ? undefined : typeof v === 'string' ? v : (v._serialized || String(v));
        const fail = (code, what) => { const e = new Error(code); e.askc = code; e.what = what; throw e };
        const clean = o => JSON.stringify(o, (k, v) =>
          (v instanceof ArrayBuffer || ArrayBuffer.isView(v) || /mediakey|secret|opaque|token|thumbnail|sidecar/i.test(k))
            ? undefined : v);
        const openDB = async () => {
          const r = indexedDB.open('model-storage');
          r.onupgradeneeded = () => r.transaction.abort();
          return p(r);
        };
        const page = async (name, after, count) => {
          const db = await openDB();
          try {
            if (!db.objectStoreNames.contains(name)) fail('missing', name + ' store');
            const store = db.transaction(name).objectStore(name);
            const range = after === null ? null : IDBKeyRange.lowerBound(after, true);
            const [keys, rows] = await Promise.all([p(store.getAllKeys(range, count)), p(store.getAll(range, count))]);
            return {keys, rows, next: keys.length === count ? keys[keys.length - 1] : null};
          } finally { db.close() }
        };
        const mod = name => {
          let found = null;
          try { found = require(name) } catch (e) {}
          if (!found) fail('missing', name);
          return found;
        };
        const messageTable = () => {
          const table = mod('WAWebSchemaMessage').getMessageTable?.();
          if (typeof table?.bulkGet !== 'function') fail('missing', 'getMessageTable().bulkGet');
          return table;
        };
        const serialiser = () => {
          const found = mod('WAWebDBMessageSerialization');
          if (typeof found.messageFromDbRow !== 'function') fail('missing', 'messageFromDbRow');
          return found;
        };
        const reactionTable = () => {
          const found = mod('WAWebSchemaReactions');
          const getter = Object.keys(found).find(k => /^get.*Table$/.test(k));
          const table = getter && found[getter]();
          if (typeof table?.all !== 'function') fail('missing', 'WAWebSchemaReactions table');
          return table;
        };
        """#
}
