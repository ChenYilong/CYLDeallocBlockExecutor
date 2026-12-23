// The lifecycle of the pages shown in one web view (a port of the Android `WebPageController`, `WebPage` and `WebPageScope`).
// It holds no React Native type and no web view library: the app's `WebView` callbacks (`onLoadStart`, `onLoad`, `onLoadEnd`,
// `onError`, `onNavigationStateChange`) call the methods of the controller, so no dependency on `react-native-webview` is added.
// Only erasable TypeScript syntax, so Node can run the sources and tests directly.
import { LifecycleRegistry } from './registry.ts';
import { LifecycleEvent } from './types.ts';
import type { LifecycleTiming } from './types.ts';

/** Why a `WebPage` was left. */
export const WebPageLeaveReason = {
  /** Another page started to load. */
  navigation: 'navigation',
  /** The same address started to load again: a reload, or a link to the address the page already shows. */
  reload: 'reload',
  /** The web view was destroyed (unmounted). */
  destroyed: 'destroyed',
} as const;
export type WebPageLeaveReasonValue = (typeof WebPageLeaveReason)[keyof typeof WebPageLeaveReason];

/** Why the main document of a page failed to load: the platform's error code and text, and the address that failed. */
export interface WebPageError {
  code: number;
  description?: string;
  url?: string;
}

/** The name of the scope every page has: `document`. */
export const WEB_PAGE_DOCUMENT = 'document';

/**
 * A scope of the JavaScript side of a `WebPage`: what is registered on it is released when the scope ends. Every page has the
 * scope `WebPage.document`, which ends when the page is left. A page can open more scopes by name (`WebPage.scope`) for parts of
 * the document that end earlier; `WebPage.endScope` ends one, and every scope still open ends with the page, before the
 * document scope. The scope is the owner of its own `registry`: a cleanup is a teardown block of that registry.
 */
export class WebPageScope {
  readonly registry: LifecycleRegistry;
  /** The page the scope belongs to. */
  readonly page: WebPage;
  /** `WEB_PAGE_DOCUMENT` for the document scope, else the name it was opened under. */
  readonly name: string;
  private ended = false;

  constructor(page: WebPage, name: string) {
    this.page = page;
    this.name = name;
    this.registry = LifecycleRegistry.of(this);
  }

  /** True once the scope ended; its cleanups have run (or are running). */
  get isEnded(): boolean {
    return this.ended;
  }

  /** How many cleanups wait for the scope to end; 0 once it ended. */
  get cleanupCount(): number {
    return this.ended ? 0 : this.registry.blockCount;
  }

  /**
   * Registers `cleanup`; it runs once, when the scope ends, in the order the cleanups were added. With a `key` it replaces the
   * cleanup added before under that key. Returns the identifier for `cancelCleanup`. On a scope that already ended there is
   * nothing to wait for: `cleanup` runs at once and 0 is returned.
   */
  addCleanup(cleanup: () => void, key?: string): number {
    if (this.ended) {
      cleanup();
      return 0;
    }
    return this.registry.addDeallocCallback(() => cleanup(), key === undefined ? {} : { key });
  }

  /** Removes one cleanup by `identifier` or by `key` without running it; true when one was removed. */
  cancelCleanup(target: { identifier: number } | { key: string }): boolean {
    return !this.ended && this.registry.cancelDeallocCallback(target);
  }

  /** Ends the scope (the page calls this). */
  end(): void {
    if (this.ended) return;
    this.ended = true;
    this.registry.runDealloc();
  }
}

/**
 * One page shown in a web view, from the start of its load until the next page starts or the web view is destroyed. It is the
 * owner object of the page: `LifecycleRegistry.of(page)` (also `registry`) takes blocks for the web page events of this page
 * alone and teardown blocks that run once when the page is left. A reload is a new page. Created by `WebPageController` only.
 * The first page (index 0) is the blank page before the first load: it never starts, and it is left without a
 * `webPageDidLeave` when the first load starts.
 */
export class WebPage {
  /** The registry whose owner is this page. */
  readonly registry: LifecycleRegistry;
  /** The address: the one the load started with, then the one of the last commit or history update. */
  url: string | undefined;
  /** True when the page loads the address the page before it showed, or when the web view reported a reload. */
  isReload: boolean;
  /** True from `webPageDidStart` on. False only for the blank page before the first load. */
  isStarted = false;
  /** True from `webPageDidCommit` on. */
  isCommitted = false;
  /** True from `webPageDidFinish` on. */
  isFinished = false;
  /** Set from `webPageDidFail` on. */
  error: WebPageError | undefined;
  /** @internal A failed page got its finish: a later failure, also for the same address, is another load. */
  failureOver = false;
  /** Set when the page is left, before `webPageDidLeave` fires. */
  leaveReason: WebPageLeaveReasonValue | undefined;
  /** The scope of the page's document: it ends when the page is left, after the named scopes and before the page's teardown blocks. */
  readonly document: WebPageScope;
  private readonly scopes = new Map<string, WebPageScope>();
  /** 0 for the blank page before the first load, one more for every page that starts. */
  readonly index: number;

  constructor(index: number, url: string | undefined, isReload: boolean) {
    this.index = index;
    this.url = url;
    this.isReload = isReload;
    this.registry = LifecycleRegistry.of(this);
    this.document = new WebPageScope(this, WEB_PAGE_DOCUMENT);
  }

  /** True from `webPageDidFail` on. */
  get isFailed(): boolean {
    return this.error !== undefined;
  }

  /** True once the page was left. */
  get isLeft(): boolean {
    return this.leaveReason !== undefined;
  }

  /** The names of the open scopes other than `document`, in the order they were opened. */
  get openScopeNames(): string[] {
    return [...this.scopes.keys()];
  }

  /**
   * The open scope `name`, opened on first use; `WEB_PAGE_DOCUMENT` gives `document`. After `endScope` the same name opens a new
   * scope. On a page that was left it gives a scope that has already ended, so a cleanup added to it runs at once.
   */
  scope(name: string): WebPageScope {
    if (name === WEB_PAGE_DOCUMENT) return this.document;
    const open = this.scopes.get(name);
    if (open !== undefined) return open;
    const scope = new WebPageScope(this, name);
    if (this.isLeft) scope.end();
    else this.scopes.set(name, scope);
    return scope;
  }

  /** Ends the open scope `name`: its cleanups run once, in the order they were added. False for the document scope (it ends with the page) and an unknown name. */
  endScope(name: string): boolean {
    const scope = this.scopes.get(name);
    if (scope === undefined) return false;
    this.scopes.delete(name);
    scope.end();
    return true;
  }

  /** The page is going away: the named scopes in the order they were opened, the document scope, then the page's teardown blocks. */
  release(): void {
    while (this.scopes.size > 0) {
      const name = this.scopes.keys().next().value as string;
      const scope = this.scopes.get(name);
      this.scopes.delete(name);
      scope?.end();
    }
    this.document.end();
    this.registry.runDealloc();
  }
}

/** The web page events, in the order a page goes through them. */
export const webPageEvents: readonly LifecycleEvent[] = [
  LifecycleEvent.webPageDidStart,
  LifecycleEvent.webPageDidCommit,
  LifecycleEvent.webPageDidFinish,
  LifecycleEvent.webPageDidFail,
  LifecycleEvent.webPageDidLeave,
];

/**
 * The lifecycle of the pages of one web view: it gives every page that loads its own owner object (`WebPage`), fires the web
 * page events and releases what was registered for a page when the page goes away.
 *
 * Events (each fires `beforeSuper` then `afterSuper` back to back, with `info.webPage`):
 * - `webPageDidStart`: `pageStarted`. Every call is a new page, also a second call for a redirect;
 * - `webPageDidCommit`: `pageCommitted`, once per page. React Native's `WebView` has no commit signal: forward it from the
 *   first progress or navigation-state callback, or never (then the event never fires);
 * - `webPageDidFinish`: `pageFinished`, once per page and never after a failure;
 * - `webPageDidFail`: `pageFailed` for the main document, once per page; a failure of a sub-resource is ignored;
 * - `webPageDidLeave`: the page before a new page, and the current page in `destroy`. Right after it the page's scopes end and
 *   the page's teardown blocks run, once.
 *
 * Where blocks go: on a page for that page alone; on the host (`registry`) for every page of this controller; on
 * `LifecycleCenter` for every web view. A same-document change of the address reported through `historyUpdated` does not end
 * the page. It relies on the order in which the web view reports its callbacks.
 */
export class WebPageController {
  /** The registry of the host: blocks added here run for the events of every page of this controller. */
  readonly registry: LifecycleRegistry;
  /** The page that is shown, held strongly here (a registry holds its owner weakly). Index 0 is the blank page before the first load. */
  currentPage: WebPage;
  /** The page that a failure reported without a start created: only the very next call, a start for the same address, may adopt it. */
  private adoptNext: WebPage | undefined;
  /** True while a page that a leave block started is left: that leave cannot start another one. */
  private replacing = false;
  /** How many leaves are running now: more than one while a block of a leave starts a page. */
  private leaving = 0;
  private destroyed = false;
  private readonly host: object;

  /** `host`: the object that also receives every page's events, typically the web view's ref object; omitted: this controller. */
  constructor(host?: object) {
    this.host = host ?? this;
    this.registry = LifecycleRegistry.of(this.host);
    this.currentPage = this.newPage(0, undefined, false);
  }

  /** True after `destroy`: no page is shown and every later call is ignored. */
  get isDestroyed(): boolean {
    return this.destroyed;
  }

  private newPage(index: number, url: string | undefined, isReload: boolean): WebPage {
    const page = new WebPage(index, url, isReload);
    page.registry.hookInstalled = true;
    page.registry.forwardToHost(this.registry, webPageEvents);
    return page;
  }

  private fire(page: WebPage, event: LifecycleEvent): void {
    const timings: LifecycleTiming[] = ['beforeSuper', 'afterSuper'];
    for (const timing of timings) page.registry.fireAutomatic(event, timing, { webPage: page });
  }

  private leave(page: WebPage, reason: WebPageLeaveReasonValue): void {
    // A block of the leave may destroy the web view: the page is already being left, so it is not left a second time.
    if (page.isLeft) return;
    page.leaveReason = reason;
    this.leaving++;
    // The cleanups run also when a block of the leave throws.
    try {
      if (page.isStarted) this.fire(page, LifecycleEvent.webPageDidLeave);
    } finally {
      try {
        page.release();
      } finally {
        this.leaving--;
      }
    }
  }

  /**
   * A page starts to load at `url`: the page before it is left (`webPageDidLeave`, its scopes and teardown blocks), then
   * `currentPage` is the new page and `webPageDidStart` fires. The reason of the leave is `reload` when `url` is the address
   * the page before it showed, else `navigation`. Returns the new page, or undefined after `destroy`. Exception: when the call
   * right before this one was `pageFailed` for a failure that had no start (it started a page of its own) and `url` is that
   * page's address, the load is the same: that page is returned, no page is left or started and nothing fires. Any other call in
   * between (the error page's commit or finish) ends that chance, and the start is a new load. A page that a block or cleanup of the leave starts is left too, before the page that was asked for is made; while that second page is left, a start is ignored.
   */
  pageStarted(url?: string): WebPage | undefined {
    if (this.destroyed || this.replacing) return undefined;
    const before = this.currentPage;
    // The start that comes right after a failure reported without a start, for the same address, is that same load: the page the
    // failure started is kept (no second page, no reload). Any other call in between ends the chance (see `adoptNext`).
    const adopt = this.adoptNext;
    this.adoptNext = undefined;
    if (adopt !== undefined && adopt === before && !before.isLeft && url === before.url) return before;
    const isReload = before.isStarted && url !== undefined && url === before.url;
    // A second block of a running leave starts a page: the page the first one started is left, and that leave starts none.
    const inLeave = this.leaving > 0 && !before.isLeft;
    if (inLeave) this.replacing = true;
    try {
      this.leave(before, isReload ? WebPageLeaveReason.reload : WebPageLeaveReason.navigation);
    } finally {
      if (inLeave) this.replacing = false;
    }
    // A block of the leave may have destroyed the web view.
    if (this.destroyed) return undefined;
    // Or started a page: that one is left too, so that every started page gets its leave and its cleanups.
    const nested = this.currentPage;
    if (nested !== before) {
      this.replacing = true;
      try {
        this.leave(nested, WebPageLeaveReason.navigation);
      } finally {
        this.replacing = false;
      }
      if (this.destroyed) return undefined;
    }
    const page = this.newPage(nested.index + 1, url, isReload);
    page.isStarted = true;
    this.currentPage = page;
    this.fire(page, LifecycleEvent.webPageDidStart);
    return page;
  }

  /** The document of the current page is committed and its content starts to show. Once per page; `url`, when given, becomes the page's address. False before the first start, for a page that failed, a second time and after `destroy`. */
  pageCommitted(url?: string): boolean {
    const page = this.currentPage;
    this.adoptNext = undefined;
    if (this.destroyed || !page.isStarted || page.isCommitted || page.isFailed) return false;
    page.isCommitted = true;
    if (url !== undefined) page.url = url;
    this.fire(page, LifecycleEvent.webPageDidCommit);
    return true;
  }

  /** The current page finished loading. Once per page. False before the first start, a second time, for a page that failed (the web view reports its error page as finished) and after `destroy`. */
  pageFinished(): boolean {
    const page = this.currentPage;
    this.adoptNext = undefined;
    if (page.isFailed) page.failureOver = true;
    if (this.destroyed || !page.isStarted || page.isFinished || page.isFailed) return false;
    page.isFinished = true;
    this.fire(page, LifecycleEvent.webPageDidFinish);
    return true;
  }

  /**
   * A load failed. Only a failure of the main document (`isMainFrame`) fails the page: `webPageDidFail` fires once, with
   * `WebPage.error`. A failure reported while no load is open (before the first start, or after the current page finished,
   * or after it failed, for another address) belongs
   * to a load whose start was not reported: a new page is started for it first, then that page fails. False for a sub-resource,
   * for a second report of the same failure (the same address, or none) before that load finished, and after `destroy`.
   */
  pageFailed(url?: string, errorCode = 0, description?: string, isMainFrame = true): boolean {
    this.adoptNext = undefined;
    const shown = this.currentPage;
    // A second report of the same failure. A failure for another address is a load whose start was not reported.
    const repeated = shown.isFailed && !shown.failureOver && (url === undefined || url === shown.url || url === shown.error?.url);
    if (this.destroyed || !isMainFrame || repeated) return false;
    let inferred = false;
    if (!shown.isStarted || shown.isFinished || shown.isFailed) {
      if (this.pageStarted(url) === undefined) return false;
      inferred = true;
    }
    // A block of the start may have destroyed the web view: the page is already left, so it does not fail.
    if (this.destroyed) return false;
    const page = this.currentPage;
    if (inferred) this.adoptNext = page;
    page.error = { code: errorCode, description, url: url ?? page.url };
    this.fire(page, LifecycleEvent.webPageDidFail);
    return true;
  }

  /** The web view updated its history for the current page: `url` becomes the page's address and `isReload` true marks it as a reload. No event fires and the page is not left. */
  historyUpdated(url?: string, isReload = false): void {
    const page = this.currentPage;
    this.adoptNext = undefined;
    if (this.destroyed || !page.isStarted) return;
    if (isReload) page.isReload = true;
    if (url !== undefined) page.url = url;
  }

  /** The web view is destroyed (unmounted): the current page is left with `destroyed`. Call it from the effect cleanup. A second call does nothing. */
  destroy(): void {
    if (this.destroyed) return;
    this.destroyed = true;
    this.leave(this.currentPage, WebPageLeaveReason.destroyed);
  }
}
