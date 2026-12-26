/// JavaScript that looks enough like the WhatsApp Web page for the payload to run against.
/// `DATA` is replaced by the invented database.
enum FakeWhatsAppPage {
    static let script = #"""
    var DATA = __DATA__;
    var attributes = {};
    var document = { documentElement: {
      setAttribute: (k, v) => { attributes[k] = String(v) },
      getAttribute: k => k in attributes ? attributes[k] : null,
      removeAttribute: k => { delete attributes[k] } } };
    var stored = { 'last-wid-md': JSON.stringify(DATA.number + ':2@c.us') };
    var localStorage = { getItem: k => k in stored ? stored[k] : null };
    var setTimeout = () => 0;
    var IDBKeyRange = { lowerBound: (after, open) => ({ after }) };
    var request = result => { const r = {}; Promise.resolve().then(() => { r.result = result; r.onsuccess && r.onsuccess() }); return r };
    var within = (name, range, count) => DATA.stores[name]
      .filter(e => !range || e[0] > range.after).sort((a, b) => a[0] < b[0] ? -1 : 1).slice(0, count);
    var indexedDB = { open: () => request({
      objectStoreNames: { contains: n => n in DATA.stores },
      close() {},
      transaction: name => ({ objectStore: () => ({
        getAllKeys: (range, count) => request(within(name, range, count).map(e => e[0])),
        getAll: (range, count) => request(within(name, range, count).map(e => e[1])),
        count: () => request(DATA.stores[name].length) }) }) }) };
    var bulkReads = [];
    var modules = {
      WAWebSchemaMessage: { getMessageTable: () => ({ bulkGet: async ids => {
        bulkReads.push(ids.length);
        const rows = new Map(DATA.stores.message);
        return ids.map(id => rows.get(id)) } }) },
      WAWebDBMessageSerialization: { messageFromDbRow: row => {
        if (row.broken) throw new TypeError('cannot decrypt 201000000009');
        return row.model } },
      WAWebSchemaReactions: { getReactionsTable: () => ({ all: async () => DATA.reactions }) } };
    var require = name => { if (!(name in modules)) throw new Error('unknown module'); return modules[name] };
    """#
}
