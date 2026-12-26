'use strict';
/* global browser, askchatsPage, askchatsProtocol */

// Connects to the AskChats app through its helper and runs the operations of page.js in WhatsApp tabs.
(() => {
  const HOST = 'com.elbedwehy.askchats';
  const ADDRESS = 'https://web.whatsapp.com/';
  const PAGES = ADDRESS + '*';
  const NO_TAB = 'no-tab';
  const FIRST_DELAY = 2000, LONGEST_DELAY = 15000, STEADY = 30000, NUMBER_WAIT = 5000;
  const LARGEST_REPLY = 48 * 1000 * 1000;

  let port = null, delay = 0, timer = null;

  const run = async (tabId, args, extra) => {
    const [frame] = await browser.scripting.executeScript(
      { target: { tabId }, world: 'MAIN', func: askchatsPage, args, ...extra });
    if (!frame || frame.error || typeof frame.result !== 'string') {
      throw new Error('WhatsApp did not run the request.');
    }
    return frame.result;
  };

  // A tab that is unloaded or still loading has no number; it must not hold up the others.
  const numberOf = async tab => {
    if (tab.discarded) return null;
    let wait;
    try {
      const number = await Promise.race([
        run(tab.id, ['number', {}, null], { injectImmediately: true }),
        new Promise(resolve => { wait = setTimeout(resolve, NUMBER_WAIT, null) })
      ]);
      return /^[0-9]{8,15}$/.test(number) ? number : null;
    } catch (e) {
      return null;
    } finally {
      clearTimeout(wait);
    }
  };

  const pages = async () => {
    const tabs = await browser.tabs.query({ url: PAGES });
    return { pages: await Promise.all(tabs.map(async tab =>
      ({ tab: tab.id, container: tab.cookieStoreId || null, number: await numberOf(tab) }))) };
  };

  const call = async params => {
    const tab = await browser.tabs.get(params.tab).catch(() => null);
    if (!tab || tab.discarded || !String(tab.url).startsWith(ADDRESS)) throw new Error(NO_TAB);
    const reply = await run(tab.id, [params.operation, params.arguments, params.account]);
    if (reply.length > LARGEST_REPLY) throw new Error('The answer from WhatsApp is too large.');
    return { reply };
  };

  const respond = async (to, message) => {
    const request = askchatsProtocol.parse(message);
    if (!request) return;
    let answer;
    if (request.error) {
      answer = { id: request.id, error: request.error };
    } else {
      try {
        const result = request.method === 'pages' ? await pages() : await call(request.params);
        answer = { id: request.id, result };
      } catch (e) {
        answer = { id: request.id, error: String(e.message || e.name) };
      }
    }
    // The helper may have gone while the page was working.
    try { to.postMessage(answer) } catch (e) {}
  };

  // The helper ends at once while the app is closed, so the wait before the next try grows.
  const connect = () => {
    if (port) return;
    clearTimeout(timer);
    const mine = browser.runtime.connectNative(HOST);
    const since = Date.now();
    port = mine;
    mine.onMessage.addListener(message => { delay = 0; respond(mine, message) });
    mine.onDisconnect.addListener(() => {
      if (port !== mine) return;
      port = null;
      if (Date.now() - since > STEADY) delay = 0;
      delay = delay ? Math.min(delay * 2, LONGEST_DELAY) : FIRST_DELAY;
      timer = setTimeout(connect, delay);
    });
  };

  // An open native port keeps this script alive. Without one it may be unloaded, and the alarm wakes it.
  browser.runtime.onStartup.addListener(connect);
  browser.runtime.onInstalled.addListener(connect);
  browser.alarms.onAlarm.addListener(connect);
  browser.alarms.create('connect', { periodInMinutes: 1 });
  connect();
})();
