'use strict';
// Runs the extension's background scripts outside Firefox, for the Swift tests: the native port is this
// process's standard input and output, and each tab is a context holding an invented WhatsApp page.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const setup = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const tabs = setup.tabs.map(tab => {
  const context = vm.createContext({ btoa });
  vm.runInContext(tab.script, context);
  return { id: tab.id, url: tab.url, cookieStoreId: tab.container, discarded: !!tab.discarded, context };
});

const event = () => {
  const listeners = [];
  return { addListener: f => listeners.push(f), emit: value => listeners.forEach(f => f(value)) };
};

const connectNative = name => {
  if (name !== 'com.elbedwehy.askchats') throw new Error('unknown host');
  const port = { onMessage: event(), onDisconnect: event() };
  let held = Buffer.alloc(0);
  process.stdin.on('data', chunk => {
    held = Buffer.concat([held, chunk]);
    while (held.length >= 4 && held.length >= 4 + held.readUInt32LE(0)) {
      const size = held.readUInt32LE(0);
      port.onMessage.emit(JSON.parse(held.subarray(4, 4 + size).toString('utf8')));
      held = held.subarray(4 + size);
    }
  });
  process.stdin.on('end', () => process.exit(0));
  port.postMessage = message => {
    const body = Buffer.from(JSON.stringify(message), 'utf8');
    const header = Buffer.alloc(4);
    header.writeUInt32LE(body.length);
    process.stdout.write(Buffer.concat([header, body]));
  };
  return port;
};

const browser = {
  runtime: { connectNative, onStartup: event(), onInstalled: event() },
  alarms: { onAlarm: event(), create: () => {} },
  tabs: {
    query: async () => tabs.filter(t => t.url.startsWith('https://web.whatsapp.com/')).map(t => ({ ...t })),
    get: async id => {
      const found = tabs.find(t => t.id === id);
      if (!found) throw new Error('No tab');
      return { ...found };
    }
  },
  scripting: {
    executeScript: async ({ target, func, args, world }) => {
      if (world !== 'MAIN') throw new Error('the page modules are only in the main world');
      const tab = tabs.find(t => t.id === target.tabId);
      // As Firefox does it: only the function's text and JSON arguments reach the page.
      const result = await vm.runInContext(`(${func.toString()}).apply(null, ${JSON.stringify(args)})`, tab.context);
      return [{ result }];
    }
  }
};

const background = vm.createContext({ browser, setTimeout, clearTimeout });
for (const file of ['page.js', 'protocol.js', 'background.js']) {
  vm.runInContext(fs.readFileSync(path.join(__dirname, '..', 'firefox', file), 'utf8'), background);
}
