// The callbacks of `react-native-webview`'s `<WebView>` for a `WebPageController`. It holds no React Native type and imports no
// web view library: an event is anything with these fields. Only erasable TypeScript syntax, so Node can run it directly.
//
// Android, as recorded with react-native-webview 13 (2026-12-23): `onLoadStart` also comes for pushState and fragment changes,
// and its `loading` is false for many real loads. `onLoadEnd` comes once for every real load and never for pushState. So a load
// reported with `loading` true starts its page at once; any other one starts it at `onLoadEnd`, together with the finish.
import type { WebPageController } from './webpage.ts';

export interface WebViewLoadEvent {
  /** `navigationType` comes on iOS only. */
  nativeEvent: { url: string; loading?: boolean; navigationType?: string };
}
export interface WebViewErrorEvent {
  nativeEvent: { url: string; code?: number; description?: string };
}
export interface WebViewCallbacks {
  onLoadStart(event: WebViewLoadEvent): void;
  onLoadEnd(event: WebViewLoadEvent): void;
  onError(event: WebViewErrorEvent): void;
  onNavigationStateChange(state: { url: string }): void;
}

interface State {
  /**
   * An `onLoadStart` whose page has not started: its address, and the page's address before it. `unsure`: another one was
   * still unresolved, so this may be a load that changed its own address, and no fragment rule applies.
   */
  pending?: { url: string; before: string | undefined; unsure: boolean };
  /** The address of a failure whose trailing `onLoadStart` is still to come. */
  trailing?: string;
  /** The last failure's address and the `onLoadEnd`s for it since. Two of them: the last one's, then a new load's. */
  failed?: { url: string; ends: number };
  /** The last `onLoadEnd`, until the next start or error: `finished` when it finished the page, `unknown` when no page had its address. */
  end?: { url: string; finished: boolean; unknown: boolean };
}

// Per controller, so the callbacks can be made again on every render.
const states = new WeakMap<WebPageController, State>();

/** A change of the fragment only, within the same document. The identical address is not one: it is a reload. */
function isFragmentChange(from: string | undefined, to: string): boolean {
  return from !== undefined && to !== from && to.includes('#') && to.split('#')[0] === from.split('#')[0];
}

/**
 * The four `<WebView>` callbacks for the controller that `controller()` returns at the time of the event (none: ignored).
 * `platform` is `Platform.OS`. Use all four.
 * `webPageDidCommit` does not fire with these: `react-native-webview` has no commit signal. It fires only when you call
 * `pageCommitted()` yourself.
 */
export function webViewCallbacks(controller: () => WebPageController | null | undefined, platform: string): WebViewCallbacks {
  const android = platform === 'android';
  const run = (body: (pages: WebPageController, state: State) => void): void => {
    const pages = controller();
    if (!pages || pages.isDestroyed) return;
    let state = states.get(pages);
    if (state === undefined) states.set(pages, state = {});
    body(pages, state);
  };
  return {
    onLoadStart: ({ nativeEvent: { url, loading, navigationType } }) => run((pages, state) => {
      const page = pages.currentPage;
      if (!android) {
        // A fragment change keeps the document, as a second tap on the same #link does. A POST form or a reload loads it anew;
        // a GET form to a #fragment does not, but looks the same here.
        const newDocument = navigationType === 'formsubmit' || navigationType === 'formresubmit' || navigationType === 'reload';
        const tappedAgain = navigationType === 'click' && url === page.url && url.includes('#');
        const sameDocument = !newDocument && (tappedAgain || isFragmentChange(page.url, url));
        if (page.isStarted && !page.isFailed && sameDocument) pages.historyUpdated(url);
        else pages.pageStarted(url);
        return;
      }
      const trailing = state.trailing;
      const unsure = state.pending !== undefined;
      const end = state.end;
      state.pending = state.trailing = state.end = undefined;
      if (!loading && trailing === url) {
        pages.historyUpdated(url);
      } else if (!loading && end?.unknown && end.url === url) {
        pages.pageStarted(url);
        pages.pageFinished();
      } else if (!loading) {
        state.pending = { url, before: page.url, unsure };
        pages.historyUpdated(url);
      } else if (!unsure && page.isStarted && !page.isFailed && isFragmentChange(page.url, url)) {
        pages.historyUpdated(url);
      } else {
        pages.pageStarted(url);
      }
    }),
    onLoadEnd: ({ nativeEvent: { url, loading } }) => run((pages, state) => {
      // iOS: the end reported for a pushState while the document is still loading is not the load's end.
      if (!android && loading) return;
      if (state.failed?.url === url) state.failed.ends++;
      const pending = state.pending;
      const unknown = pending?.url !== url && pages.currentPage.url !== url;
      if (pending?.url === url) {
        state.pending = undefined;
        const page = pages.currentPage;
        if (pending.unsure || !page.isStarted || page.isFailed || !isFragmentChange(pending.before, url)) {
          // The page that is left gets its own address back first.
          pages.historyUpdated(pending.before);
          pages.pageStarted(url);
        }
      }
      // Also called for a failed load: after onError, and on Android once more before it, with the address about to fail.
      const page = pages.currentPage;
      const finished = !page.isFailed && (!android || url === page.url) && pages.pageFinished();
      state.end = { url, finished, unknown };
    }),
    onError: ({ nativeEvent: { url, code, description } }) => run((pages, state) => {
      if (android) {
        // Every failed load gives onLoadEnd, onError, onLoadEnd; an SSL failure gives no onLoadStart to tell two apart.
        const again = state.failed?.url === url && state.failed.ends >= 2 && pages.currentPage.isFailed;
        state.pending = undefined;
        state.failed = { url, ends: 0 };
        // An error page (negative codes) reports one more start. An SSL failure (0 to 5) may not: nothing is skipped then.
        // Nor does a load whose document had already started: its onLoadEnd finished the page.
        state.trailing = (code ?? -1) < 0 && !(state.end?.finished && state.end.url === url) ? url : undefined;
        state.end = undefined;
        // A failed load reports no start: one for another address than the page's is a page of its own.
        if (again || pages.currentPage.url !== url) pages.pageStarted(url);
      }
      // iOS reports the address of the page before, or none; the page that is loading has the right one.
      pages.pageFailed(android ? url : pages.currentPage.url, code, description);
      // The next start is never this failure's own load here: without this, a start for its address would be taken as that.
      if (android) pages.historyUpdated();
    }),
    // iOS only: on Android this also runs just before onError, with the address of a load that has not started.
    onNavigationStateChange: ({ url }) => run((pages) => {
      if (!android) pages.historyUpdated(url);
    }),
  };
}
