// The `<WebView>` wiring of docs/Usage-ReactNative.md, fed with the callback sequences recorded with react-native-webview 13
// on an Android emulator (API 37, 2026-12-23), one run. `loading` is what each event carried.
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { LifecycleCenter, WebPageController, webPageEvents } from '../src/index.ts';

let pages: WebPageController;
let log: string[];

interface Native { url: string; loading: boolean }
const android = true;
const wiring = {
  onLoadStart: (n: Native) => {
    const page = pages.currentPage;
    const load = !android || n.loading || !page.isStarted || (page.isFailed && n.url !== page.url);
    if (load) pages.pageStarted(n.url);
    else pages.historyUpdated(n.url);
  },
  onLoadEnd: (n: Native) => {
    const page = pages.currentPage;
    if (!page.isFailed && (!android || n.url === page.url)) pages.pageFinished();
  },
  onError: (n: Native) => pages.pageFailed(n.url, -1, 'net::ERR_EMPTY_RESPONSE'),
  onNavigationStateChange: (n: Native) => { if (!android) pages.historyUpdated(n.url); },
};

// One recorded line each.
const on = (event: keyof typeof wiring, url: string, loading = false) => wiring[event]({ url, loading });

beforeEach(() => {
  LifecycleCenter.reset();
  pages = new WebPageController({});
  log = [];
  for (const e of webPageEvents) {
    pages.registry.addLifecycleCallback(e, (_o, _i, info) => {
      const page = info.webPage as { url?: string; isReload: boolean };
      log.push(`${e} ${page.url}${page.isReload ? ' reload' : ''}`);
    });
  }
});

function normalLoad(): void {
  on('onLoadStart', '/a', true);
  on('onNavigationStateChange', '/a', true);
  on('onLoadEnd', '/a');
  on('onNavigationStateChange', '/a');
}
function pushState(): void {
  on('onLoadStart', '/pushed');
  on('onNavigationStateChange', '/pushed');
}
function fragment(): void {
  on('onLoadStart', '/pushed#frag');
  on('onNavigationStateChange', '/pushed#frag');
  on('onLoadEnd', '/pushed#frag');
  on('onNavigationStateChange', '/pushed#frag');
}
function failedLoad(url = '/empty'): void {
  on('onLoadEnd', url);
  on('onNavigationStateChange', url);
  on('onError', url);
  on('onLoadEnd', url);
  on('onLoadStart', url);
  on('onNavigationStateChange', url);
}
const afterA = (...steps: (() => void)[]) => { normalLoad(); log.length = 0; for (const s of steps) s(); };

test('case 1, a normal load: start and finish', () => {
  normalLoad();
  assert.deepEqual(log, ['webPageDidStart /a', 'webPageDidFinish /a']);
});

test('case 2, pushState: no event, the page has the new address', () => {
  afterA(pushState);
  assert.deepEqual(log, []);
  assert.equal(pages.currentPage.url, '/pushed');
  assert.equal(pages.currentPage.index, 1);
});

test('case 3, a fragment: no event, the page has the new address', () => {
  afterA(pushState, fragment);
  assert.deepEqual(log, []);
  assert.equal(pages.currentPage.url, '/pushed#frag');
  assert.equal(pages.currentPage.index, 1);
});

test('case 4, a failed load: the page before is left, one page fails, none finishes', () => {
  afterA(pushState, fragment, () => failedLoad());
  assert.deepEqual(log, ['webPageDidLeave /pushed#frag', 'webPageDidStart /empty', 'webPageDidFail /empty']);
});

test('a second failed load is one more page', () => {
  afterA(() => failedLoad(), () => { log.length = 0; }, () => failedLoad('/nohost'));
  assert.deepEqual(log, ['webPageDidLeave /empty', 'webPageDidStart /nohost', 'webPageDidFail /nohost']);
});

test('a failed load does not finish the page that was still loading', () => {
  on('onLoadStart', '/slow', true);
  failedLoad();
  assert.equal(log.some((l) => l.startsWith('webPageDidFinish')), false, log.join(', '));
});

// `loading` is `progress != 100` on Android, so a load that is already complete when it is reported has loading false.
test('a first load reported with loading false still starts a page', () => {
  on('onLoadStart', '/a');
  on('onLoadEnd', '/a');
  assert.deepEqual(log, ['webPageDidStart /a', 'webPageDidFinish /a']);
});

test('after a failed load, another address with loading false is a new page', () => {
  afterA(() => failedLoad(), () => { log.length = 0; });
  on('onLoadStart', '/b');
  on('onLoadEnd', '/b');
  assert.deepEqual(log, ['webPageDidLeave /empty', 'webPageDidStart /b', 'webPageDidFinish /b']);
});

// Known limit: Android reports loading true for a history change made before the load is done, so it looks like a new load.
test('a pushState while the page is still loading is taken as a new page', () => {
  on('onLoadStart', '/a', true);
  log.length = 0;
  on('onLoadStart', '/a?x', true);
  assert.deepEqual(log, ['webPageDidLeave /a', 'webPageDidStart /a?x']);
});
