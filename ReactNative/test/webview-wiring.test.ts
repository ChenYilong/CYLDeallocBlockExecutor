// The `<WebView>` wiring of docs/Usage-ReactNative.md, fed with the callback order recorded with react-native-webview 13 on an
// Android emulator (2026-12-23). `onLoad`, `onLoadEnd`, `onError` also follow the library's `WebViewShared.tsx`: every finish
// event ends with `onNavigationStateChange`, and Android sends a finish before the error of a failed load.
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { LifecycleCenter, WebPageController, webPageEvents } from '../src/index.ts';

let pages: WebPageController;
let log: string[];

const platform: string = 'android';
const android = platform === 'android';
const wiring = {
  onLoadStart: (url: string) => pages.pageStarted(url),
  onLoadEnd: (url: string) => {
    const page = pages.currentPage;
    if (!page.isFailed && (!android || url === page.url)) pages.pageFinished();
  },
  onError: (url: string, code: number, description: string) => pages.pageFailed(url, code, description),
  onNavigationStateChange: (url: string) => { if (!android) pages.historyUpdated(url); },
};

// What react-native-webview calls for one native event.
const loadStart = (url: string) => { wiring.onLoadStart(url); wiring.onNavigationStateChange(url); };
const loadFinish = (url: string) => { wiring.onLoadEnd(url); wiring.onNavigationStateChange(url); };
const loadError = (url: string, code: number, description: string) => { wiring.onError(url, code, description); wiring.onLoadEnd(url); };

beforeEach(() => {
  LifecycleCenter.reset();
  pages = new WebPageController({});
  log = [];
  for (const e of webPageEvents) {
    pages.registry.addLifecycleCallback(e, (_o, _i, info) => {
      const page = info.webPage as { url?: string; isReload: boolean; leaveReason?: string };
      log.push(`${e} ${page.url}${e === 'webPageDidStart' && page.isReload ? ' reload' : ''}`);
    });
  }
  loadStart('http://h/500');
  loadFinish('http://h/500');
  log.length = 0;
});

// `loading` was false for many fast real loads on Android, so every onLoadStart is a new page, a pushState included.
test(`${platform}: every load start leaves the page before and starts one`, () => {
  loadStart('http://h/d');
  assert.deepEqual(log, ['webPageDidLeave http://h/500', 'webPageDidStart http://h/d']);
});

/** One failed load as recorded: finish, error, finish, then a start. */
function failedLoad(url: string, code: number, description: string): void {
  loadFinish(url);
  loadError(url, code, description);
  loadStart(url);
}

test(`${platform}: a failed load is one page that fails, and it never finishes`, () => {
  failedLoad('http://h/empty', -1, 'net::ERR_EMPTY_RESPONSE');
  assert.deepEqual(log, [
    'webPageDidLeave http://h/500', 'webPageDidStart http://h/empty', 'webPageDidFail http://h/empty',
  ]);
});

test(`${platform}: a second failed load after it is one more page`, () => {
  failedLoad('http://h/empty', -1, 'net::ERR_EMPTY_RESPONSE');
  log.length = 0;
  failedLoad('http://nohost.invalid/', -2, 'net::ERR_NAME_NOT_RESOLVED');
  assert.deepEqual(log, [
    'webPageDidLeave http://h/empty', 'webPageDidStart http://nohost.invalid/', 'webPageDidFail http://nohost.invalid/',
  ]);
});

test(`${platform}: a failed load does not finish the page that was still loading`, () => {
  loadStart('http://h/slow');
  log.length = 0;
  failedLoad('http://h/empty', -1, 'net::ERR_EMPTY_RESPONSE');
  assert.equal(log.some((l) => l.startsWith('webPageDidFinish')), false, log.join(', '));
});
