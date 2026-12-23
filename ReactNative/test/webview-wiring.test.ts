// `webViewCallbacks`, fed with the callback sequences recorded with react-native-webview 13 on an Android emulator (API 37,
// 2026-12-23). `loading` is what each onLoadStart carried.
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { LifecycleCenter, WebPageController, webPageEvents, webViewCallbacks } from '../src/index.ts';

let pages: WebPageController;
let log: string[];

function watch(): void {
  for (const e of webPageEvents) {
    pages.registry.addLifecycleCallback(e, (_o, _i, info) => {
      if (info.timing !== 'afterSuper') return;
      const page = info.webPage as { url?: string; isReload: boolean; leaveReason?: string };
      const note = e === 'webPageDidLeave' ? ` (${page.leaveReason})` : '';
      log.push(`${e.slice('webPageDid'.length)} ${page.url}${note}`);
    });
  }
}

beforeEach(() => {
  LifecycleCenter.reset();
  pages = new WebPageController({});
  log = [];
  watch();
});

// Made for every event, as a component that renders again does.
const on = (platform = 'android') => webViewCallbacks(() => pages, platform);
const start = (url: string, loading = false) => on().onLoadStart({ nativeEvent: { url, loading } });
const nav = (url: string) => on().onNavigationStateChange({ url });
const end = (url: string) => on().onLoadEnd({ nativeEvent: { url, loading: false } });
const error = (url: string) => on().onError({ nativeEvent: { url, code: -1, description: 'net::ERR_EMPTY_RESPONSE' } });

const load = (url: string, loading = false) => { start(url, loading); nav(url); end(url); nav(url); };
const push = (url: string) => { start(url); nav(url); };
const fail = (url: string) => { end(url); nav(url); error(url); end(url); start(url); nav(url); };
const clear = () => { log.length = 0; };
const loaded = () => { load('/a'); clear(); };
const replaced = (from: string, to: string, reason = 'navigation') => [`Leave ${from} (${reason})`, `Start ${to}`];

test('a fast first load starts and finishes at its end', () => {
  start('/a');
  nav('/a');
  assert.deepEqual(log, []);
  end('/a');
  assert.deepEqual(log, ['Start /a', 'Finish /a']);
});

test('a slow load starts at once', () => {
  loaded();
  start('/b', true);
  assert.deepEqual(log, replaced('/a', '/b'));
  end('/b');
  assert.deepEqual(log, [...replaced('/a', '/b'), 'Finish /b']);
});

test('a fast load leaves the page before with its own address', () => {
  loaded();
  load('/b');
  assert.deepEqual(log, [...replaced('/a', '/b'), 'Finish /b']);
});

test('a fast reload is a new page with reason reload', () => {
  loaded();
  load('/a');
  assert.deepEqual(log, [...replaced('/a', '/a', 'reload'), 'Finish /a']);
});

test('pushState: no event, the page has the new address', () => {
  loaded();
  push('/pushed');
  assert.deepEqual(log, []);
  assert.equal(pages.currentPage.url, '/pushed');
});

test('a fragment change, with loading false or true: no event', () => {
  loaded();
  load('/a#x');
  load('/a#y', true);
  assert.deepEqual(log, []);
  assert.equal(pages.currentPage.url, '/a#y');
});

test('going back from a fragment to the address without it counts as a load', () => {
  loaded();
  load('/a#x');
  load('/a');
  assert.deepEqual(log, [...replaced('/a#x', '/a'), 'Finish /a']);
});

const failed = (from: string, url: string, reason = 'navigation') => [...replaced(from, url, reason), `Fail ${url}`];

test('a failed load: one leave, one start, one fail', () => {
  loaded();
  fail('/empty');
  assert.deepEqual(log, failed('/a', '/empty'));
});

test('a failed load after pushState leaves the pushed address', () => {
  loaded();
  push('/pushed');
  fail('/empty');
  assert.deepEqual(log, failed('/pushed', '/empty'));
});

test('the same address failing again is one more page', () => {
  loaded();
  fail('/empty');
  clear();
  fail('/empty');
  assert.deepEqual(log, failed('/empty', '/empty', 'reload'));
});

for (const loading of [false, true]) {
  test(`the same address loading after a failure, loading ${loading}`, () => {
    loaded();
    fail('/empty');
    clear();
    load('/empty', loading);
    assert.deepEqual(log, [...replaced('/empty', '/empty', 'reload'), 'Finish /empty']);
  });
}

test('an interrupted load is left', () => {
  loaded();
  start('/x', true);
  clear();
  start('/y', true);
  end('/y');
  assert.deepEqual(log, [...replaced('/x', '/y'), 'Finish /y']);
});

test('a failed load does not finish the page that was still loading', () => {
  start('/slow', true);
  fail('/empty');
  assert.deepEqual(log, ['Start /slow', ...failed('/slow', '/empty')]);
});

test('an SSL failure of another address while a page is loading leaves that page', () => {
  loaded();
  start('/slow', true);
  clear();
  sslFail('/ssl');
  assert.deepEqual(log, failed('/slow', '/ssl'));
});

// Known limit, pinned: the sample order of an inline pushState during a load.
test('a pushState during a load splits the page', () => {
  loaded();
  start('/inline-push', true);
  nav('/inline-push');
  clear();
  start('/inline-pushed', true);
  end('/inline-pushed');
  assert.deepEqual(log, [...replaced('/inline-push', '/inline-pushed'), 'Finish /inline-pushed']);
});

// A hash router: the loading page changes its own fragment before its load ends. No real load may be missed.
for (const [first, second] of [[false, false], [false, true]]) {
  test(`a fast load that changes its fragment inline is not missed, loading ${first} then ${second}`, () => {
    loaded();
    start('/b', first);
    nav('/b');
    start('/b#x', second);
    nav('/b#x');
    end('/b#x');
    assert.equal(log.filter((l) => l.startsWith('Start ')).length, 1, log.join(', '));
    assert.equal(log.filter((l) => l.startsWith('Leave ')).length, 1, log.join(', '));
    assert.equal(log.at(-1), 'Finish /b#x');
  });
}

// The price of the two tests above: the same callbacks come for a pushState and a later fragment change.
test('a fragment change right after a pushState counts as a load', () => {
  loaded();
  push('/pushed');
  load('/pushed#frag');
  assert.deepEqual(log, [...replaced('/pushed', '/pushed#frag'), 'Finish /pushed#frag']);
});

// Known limit, pinned: the end that comes before the error looks like the end of the pushState.
test('a failed load of the pushed address gives one page too many', () => {
  loaded();
  push('/p');
  fail('/p');
  assert.equal(log.filter((l) => l.startsWith('Start ')).length, 2, log.join(', '));
  assert.equal(log.at(-1), 'Fail /p');
});

// The library reports an SSL failure with the certificate error code (0 to 5), and no error page may follow it.
test('a load of the same address right after an SSL failure is not missed', () => {
  loaded();
  end('/ssl');
  on().onError({ nativeEvent: { url: '/ssl', code: 3, description: 'SSL error' } });
  end('/ssl');
  clear();
  load('/ssl');
  assert.deepEqual(log, [...replaced('/ssl', '/ssl', 'reload'), 'Finish /ssl']);
});

// As logged for an SSL failure (2026-12-23): no onLoadStart at all, not before and not after.
const sslFail = (url: string) => { end(url); on().onError({ nativeEvent: { url, code: 3, description: 'SSL error' } }); end(url); };

test('the same address failing SSL again and again is a new page each time', () => {
  loaded();
  sslFail('/ssl');
  assert.deepEqual(log, failed('/a', '/ssl'));
  clear();
  sslFail('/ssl');
  sslFail('/ssl');
  assert.deepEqual(log, [...failed('/ssl', '/ssl', 'reload'), ...failed('/ssl', '/ssl', 'reload')]);
});

test('an error reported twice with no new load end is one failure', () => {
  loaded();
  sslFail('/ssl');
  clear();
  on().onError({ nativeEvent: { url: '/ssl', code: 3 } });
  assert.deepEqual(log, []);
});

test('a slow load of the address right after its SSL failure is a new page', () => {
  loaded();
  sslFail('/ssl');
  clear();
  load('/ssl', true);
  assert.deepEqual(log, [...replaced('/ssl', '/ssl', 'reload'), 'Finish /ssl']);
});

// Known limit, pinned: the end that comes before the error cannot be told from the end of the load.
test('a failed reload of the address still loading reports a finish first', () => {
  loaded();
  start('/slow', true);
  clear();
  fail('/slow');
  assert.deepEqual(log, ['Finish /slow', ...failed('/slow', '/slow', 'reload')]);
});

// Orders measured at 0259c61 on an Android emulator (API 37, 5 runs per case). `end` / `start` / `error` as above.
/** A load whose body is cut off after its document started (4 of 5 runs): no onLoadStart follows the error. */
const cutOff = (url: string) => { start(url, true); end(url); error(url); end(url); };

test('after a load that failed with its document started, a fast reload is reported', () => {
  loaded();
  cutOff('/x');
  clear();
  start('/x');
  end('/x');
  assert.deepEqual(log, [...replaced('/x', '/x', 'reload'), 'Finish /x']);
});

test('an end before its start, with loading false, is one load', () => {
  loaded();
  end('/500');
  start('/500');
  assert.deepEqual(log, [...replaced('/a', '/500'), 'Finish /500']);
});

// Known limits, pinned.
test('limit: a load that fails after its document started gives two pages, the first with a false finish', () => {
  loaded();
  cutOff('/x');
  assert.deepEqual(log, [...replaced('/a', '/x'), 'Finish /x', ...failed('/x', '/x', 'reload')]);
});

test('limit: an empty error response reported with loading true never finishes', () => {
  loaded();
  end('/500');
  start('/500', true);
  assert.deepEqual(log, replaced('/a', '/500'));
});

// Measured at 4fc035f (8 of 8 with `loading` false both times).
test('limit: the same empty error response again, loading false, gives no event', () => {
  loaded();
  end('/500');
  start('/500');
  clear();
  end('/500');
  start('/500');
  assert.deepEqual(log, []);
});

// Derived from the measured orders, not measured as a whole.
test('limit: after a failed reload of a loading page, the next failure gives one page too many', () => {
  loaded();
  start('/slow', true);
  fail('/slow');
  clear();
  fail('/slow');
  assert.equal(log.filter((l) => l.startsWith('Start ')).length, 2, log.join(', '));
  assert.ok(log.some((l) => l.startsWith('Finish ')), log.join(', '));
  assert.equal(log.at(-1), 'Fail /slow');
});

test('limit: after an SSL failure through location.href, a fast load of that address finishes at its start', () => {
  loaded();
  end('/ssl');
  start('/ssl');
  assert.deepEqual(log, [...replaced('/a', '/ssl'), 'Finish /ssl']);
});

// iOS was not run; the orders below follow the library's source and a macOS WKWebView probe.
const iosStart = (url: string) => on('ios').onLoadStart({ nativeEvent: { url, loading: true } });
const iosEnd = (url: string, loading = false) => on('ios').onLoadEnd({ nativeEvent: { url, loading } });

test('ios: a fragment change after the finish keeps the page', () => {
  iosStart('/a');
  iosEnd('/a');
  clear();
  iosStart('/a#x');
  iosEnd('/a#x');
  assert.deepEqual(log, []);
  assert.equal(pages.currentPage.url, '/a#x');
});

test('ios: a fragment change during the load keeps the page', () => {
  iosStart('/a');
  iosStart('/a#x');
  iosEnd('/a#x');
  assert.deepEqual(log, ['Start /a', 'Finish /a#x']);
});

test('ios: a pushState during the load does not finish the page', () => {
  iosStart('/a');
  iosEnd('/pushed', true);
  assert.deepEqual(log, ['Start /a']);
  iosEnd('/pushed');
  assert.deepEqual(log, ['Start /a', 'Finish /a']);
});

for (const reported of ['/a', '']) {
  test(`ios: a failure reported with the address "${reported}" fails the page that is loading`, () => {
    iosStart('/x');
    clear();
    on('ios').onError({ nativeEvent: { url: reported, code: -1 } });
    assert.deepEqual(log, ['Fail /x']);
    assert.equal(pages.currentPage.error?.url, '/x');
  });
}

// iOS was not run: this follows the order of the library's source.
test('ios: start and finish follow the callbacks, pushState only updates the address', () => {
  const ios = on('ios');
  ios.onLoadStart({ nativeEvent: { url: '/a', loading: false } });
  ios.onLoadEnd({ nativeEvent: { url: '/a' } });
  ios.onNavigationStateChange({ url: '/pushed' });
  assert.deepEqual(log, ['Start /a', 'Finish /a']);
  assert.equal(pages.currentPage.url, '/pushed');
});

const iosNav = (url: string, navigationType: string, loading = false) => on('ios').onLoadStart({ nativeEvent: { url, loading, navigationType } });
// A finished page at `url`, with the log cleared.
const iosAt = (url: string) => { iosStart(url); iosEnd(url); clear(); };

for (const type of ['formsubmit', 'formresubmit', 'reload']) {
  // The helper's rule only: for a real reload the library may send no start (the limit pinned below).
  test(`ios: a start of type ${type} is never taken for a fragment change`, () => {
    iosAt('/a');
    iosNav('/a#', type);
    iosEnd('/a#');
    assert.deepEqual(log, [...replaced('/a', '/a#'), 'Finish /a#']);
  });
}

test('ios: a second tap on the same fragment link keeps the page', () => {
  for (const url of ['/a#x', '/a#']) {
    iosAt('/a');
    iosNav(url, 'click');
    iosEnd(url);
    clear();
    iosNav(url, 'click');
    iosEnd(url);
    assert.deepEqual(log, [], url);
  }
});

test('ios: a tap on a link to the same address without a fragment is a reload', () => {
  iosAt('/a');
  iosNav('/a', 'click', true);
  assert.deepEqual(log, replaced('/a', '/a', 'reload'));
});

// Known limits, pinned.
test('limit: ios: location.href set to the same fragment address again counts as a reload', () => {
  iosAt('/a#x');
  iosNav('/a#x', 'other');
  iosEnd('/a#x');
  assert.deepEqual(log, [...replaced('/a#x', '/a#x', 'reload'), 'Finish /a#x']);
});

test('limit: ios: a reload of a page whose fragment was added later gives no start and is not seen', () => {
  iosAt('/a');
  iosNav('/a#z', 'click');
  iosEnd('/a#z');
  clear();
  iosEnd('/a#z');
  assert.deepEqual(log, []);
});

test('limit: ios: going back to a page with an added fragment from another page is not seen', () => {
  iosAt('/b');
  iosNav('/b#x', 'click');
  iosEnd('/b#x');
  iosAt('/post');
  iosEnd('/b#x');
  assert.deepEqual(log, []);
});

test('ios: a second tap on a link that failed starts it again', () => {
  iosAt('/a');
  iosNav('/dead#k', 'click');
  on('ios').onError({ nativeEvent: { url: '/a', code: -1003, description: 'no host' } });
  iosEnd('/a');
  clear();
  iosNav('/dead#k', 'click');
  assert.deepEqual(log, replaced('/dead#k', '/dead#k', 'reload'));
});

test('limit: ios: a reload after a pushState gives no start and is not seen', () => {
  iosAt('/a');
  iosEnd('/p');
  iosEnd('/p');
  assert.deepEqual(log, []);
});

test('limit: ios: going back to a pushState address restored from the back/forward cache is not seen', () => {
  iosAt('/b');
  iosEnd('/b2');
  iosAt('/post');
  iosEnd('/b2');
  assert.deepEqual(log, []);
});

test('limit: a real load of the page address with another fragment is not reported', () => {
  load('/post');
  clear();
  load('/post#c5');
  load('/post#c6', true);
  assert.deepEqual(log, []);
});

test('limit: after a cancelled load, a pushState to that address counts as a load', () => {
  loaded();
  end('/d');
  push('/d');
  assert.deepEqual(log, [...replaced('/a', '/d'), 'Finish /d']);
});

test('limit: after a cancelled load, a fast load of that address is finished at its start', () => {
  loaded();
  end('/d');
  start('/d');
  assert.deepEqual(log, [...replaced('/a', '/d'), 'Finish /d']);
  nav('/d');
  end('/d');
  assert.equal(log.length, 3);
});

// Assumed order, not measured.
test('limit: an empty error response for the address already shown, loading false, gives no event', () => {
  loaded();
  end('/a');
  start('/a');
  assert.deepEqual(log, []);
});

test('a replaceState with its own address after a fast first load is no load', () => {
  start('/a');
  end('/a');
  push('/a');
  assert.deepEqual(log, ['Start /a', 'Finish /a']);
});

test('events without a controller or after destroy are ignored', () => {
  webViewCallbacks(() => null, 'android').onLoadEnd({ nativeEvent: { url: '/a' } });
  pages.destroy();
  load('/a', true);
  fail('/b');
  assert.deepEqual(log, []);
});
