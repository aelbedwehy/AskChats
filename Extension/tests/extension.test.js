'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const folder = path.join(__dirname, '..', 'firefox');
const source = name => fs.readFileSync(path.join(folder, name), 'utf8');
const load = (name, value, globals = {}) => {
  const context = vm.createContext(globals);
  vm.runInContext(source(name), context);
  return vm.runInContext(value, context);
};
// Values from another context compare by their JSON.
const plain = value => JSON.parse(JSON.stringify(value));

const protocol = load('protocol.js', 'askchatsProtocol');
const parse = message => plain(protocol.parse(message));
const call = (params = {}) => ({
  id: 3, method: 'call',
  params: { tab: 1, account: '201000000001', operation: 'state', arguments: {}, ...params }
});

test('accepts the two requests', () => {
  assert.deepStrictEqual(parse({ id: 1, method: 'pages', params: {} }), { id: 1, method: 'pages' });
  assert.deepStrictEqual(parse(call()), call());
  const records = call({ operation: 'records', arguments: { store: 'group-metadata', after: null, count: 4000 } });
  assert.deepStrictEqual(parse(records), records);
});

test('rejects everything else', () => {
  const rejected = [
    { id: 1, method: 'eval', params: { code: 'alert(1)' } },
    { id: 1, method: 'pages', params: { code: 'x' } },
    { id: 1, method: 'call' },
    call({ operation: 'number' }), call({ operation: 'constructor' }), call({ operation: '__proto__' }),
    call({ tab: -1 }), call({ tab: '1' }), call({ account: 'me' }), call({ account: null }),
    call({ arguments: { extra: 1 } }), call({ arguments: null }), call({ arguments: [] }),
    { ...call(), params: { ...call().params, code: 'x' } },
    call({ operation: 'records', arguments: { store: 'signal-key', after: null, count: 1 } }),
    call({ operation: 'records', arguments: { store: 'chat', after: null, count: 0 } }),
    call({ operation: 'records', arguments: { store: 'chat', after: null } }),
    call({ operation: 'messageIDs', arguments: { after: {}, count: 1 } }),
    call({ operation: 'messages', arguments: { ids: [1] } }),
    call({ operation: 'messages', arguments: { ids: Array(2001).fill('a') } }),
    call({ operation: 'file', arguments: { messageID: 'x'.repeat(513) } })
  ];
  for (const message of rejected) {
    const answer = parse(message);
    assert.strictEqual(answer.error, 'The request was not understood.', JSON.stringify(message).slice(0, 200));
  }
  for (const message of [null, 'x', [], {}, { id: 'a', method: 'pages' }, { id: 1, result: {} }]) {
    assert.strictEqual(protocol.parse(message), null);
  }
});

test('the page script refuses other operations and other numbers', async () => {
  const page = load('page.js', 'askchatsPage', {
    localStorage: { getItem: () => '"201000000001:2@c.us"' }
  });
  assert.strictEqual(page('number'), '201000000001');
  for (const operation of ['constructor', 'toString', '__proto__', 'eval']) {
    assert.strictEqual(JSON.parse(await page(operation, {}, '201000000001')).error, 'arguments');
  }
  assert.deepStrictEqual(JSON.parse(await page('state', {}, '201000000002')),
    { error: 'account', found: '201000000001' });
  assert.strictEqual(JSON.parse(await page('state', {}, null)).error, 'account');
});

test('a closed app is tried again within 15 seconds', () => {
  const waits = [], disconnects = [];
  const event = () => ({ addListener: () => {} });
  let again = null;
  const browser = {
    runtime: {
      connectNative: () => ({
        onMessage: event(), onDisconnect: { addListener: f => disconnects.push(f) }
      }),
      onStartup: event(), onInstalled: event()
    },
    alarms: { onAlarm: event(), create: () => {} }
  };
  load('background.js', '0', {
    browser,
    setTimeout: (f, wait) => { again = f; waits.push(wait) },
    clearTimeout: () => {}
  });
  for (let i = 0; i < 8; i++) {
    disconnects[disconnects.length - 1]();
    again();
  }
  assert.deepStrictEqual(waits, [2000, 4000, 8000, 15000, 15000, 15000, 15000, 15000]);
});

test('the manifest asks for nothing more than it needs', () => {
  const manifest = JSON.parse(source('manifest.json'));
  assert.deepStrictEqual(manifest.permissions, ['nativeMessaging', 'scripting', 'alarms']);
  assert.deepStrictEqual(manifest.host_permissions, ['https://web.whatsapp.com/*']);
  assert.strictEqual(manifest.browser_specific_settings.gecko.id, 'askchats@elbedwehy.com');
  assert.ok(manifest.browser_specific_settings.gecko.data_collection_permissions.required
    .includes('personalCommunications'));
});
