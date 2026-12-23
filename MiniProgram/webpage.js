// The lifecycle of the pages shown in one web view (a port of the Android `WebPageController`, `WebPage` and `WebPageScope`).
// It holds no Mini Program API: the events of the `<web-view>` component (`bindload`, `binderror`, the page's `onUnload`) call the
// methods of the controller. The `<web-view>` has no start and no commit signal: `pageStarted` is called when the page sets or
// changes the `src`, `pageFinished` from `bindload`, `pageFailed` from `binderror`; `pageCommitted` is never called.
// No class fields, no optional chaining, no nullish coalescing: WeChat DevTools' es6 compile drops a module that has them.
const { LifecycleRegistry } = require('./registry');
const { LifecycleEvent } = require('./types');

/** Why a `WebPage` was left. */
const WebPageLeaveReason = {
  /** Another page started to load. */
  navigation: 'navigation',
  /** The same address started to load again: a reload, or a link to the address the page already shows. */
  reload: 'reload',
  /** The web view was destroyed (the page's `onUnload`). */
  destroyed: 'destroyed',
};

/** The name of the scope every page has: `document`. */
const WEB_PAGE_DOCUMENT = 'document';

/**
 * A scope of the JavaScript side of a `WebPage`: what is registered on it is released when the scope ends. Every page has the
 * scope `WebPage.document`, which ends when the page is left. A page can open more scopes by name (`WebPage.scope`) for parts of
 * the document that end earlier; `WebPage.endScope` ends one, and every scope still open ends with the page, before the
 * document scope. The scope is the owner of its own `registry`: a cleanup is a teardown block of that registry.
 */
class WebPageScope {
  constructor(page, name) {
    /** The page the scope belongs to. */
    this.page = page;
    /** `WEB_PAGE_DOCUMENT` for the document scope, else the name it was opened under. */
    this.name = name;
    this.ended = false; // NOSONAR S7757: WeChat DevTools drops class fields
    this.registry = LifecycleRegistry.of(this);
  }

  /** True once the scope ended; its cleanups have run (or are running). */
  get isEnded() {
    return this.ended;
  }

  /** How many cleanups wait for the scope to end; 0 once it ended. */
  get cleanupCount() {
    return this.ended ? 0 : this.registry.blockCount;
  }

  /**
   * Registers `cleanup`; it runs once, when the scope ends, in the order the cleanups were added. With a `key` it replaces the
   * cleanup added before under that key. Returns the identifier for `cancelCleanup`. On a scope that already ended there is
   * nothing to wait for: `cleanup` runs at once and 0 is returned.
   */
  addCleanup(cleanup, key) {
    if (this.ended) {
      cleanup();
      return 0;
    }
    return this.registry.addDeallocCallback(() => cleanup(), key === undefined ? {} : { key });
  }

  /** Removes one cleanup by `{ identifier }` or `{ key }` without running it; true when one was removed. */
  cancelCleanup(target) {
    return !this.ended && this.registry.cancelDeallocCallback(target);
  }

  /** Ends the scope (the page calls this). */
  end() {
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
class WebPage {
  constructor(index, url, isReload) {
    /** 0 for the blank page before the first load, one more for every page that starts. */
    this.index = index;
    /** The address: the one the load started with, then the one of the last commit or history update. */
    this.url = url;
    /** True when the page loads the address the page before it showed, or when the web view reported a reload. */
    this.isReload = isReload;
    /** True from `webPageDidStart` on. False only for the blank page before the first load. */
    this.isStarted = false; // NOSONAR S7757: WeChat DevTools drops class fields
    /** True from `webPageDidCommit` on. */
    this.isCommitted = false; // NOSONAR S7757: WeChat DevTools drops class fields
    /** True from `webPageDidFinish` on. */
    this.isFinished = false; // NOSONAR S7757: WeChat DevTools drops class fields
    /** Set from `webPageDidFail` on: `{ code, description, url }`. */
    this.error = undefined;
    this.failureOver = false;
    /** Set when the page is left, before `webPageDidLeave` fires. */
    this.leaveReason = undefined;
    this.scopes = new Map();
    this.registry = LifecycleRegistry.of(this);
    /** The scope of the page's document: it ends when the page is left, after the named scopes and before the page's teardown blocks. */
    this.document = new WebPageScope(this, WEB_PAGE_DOCUMENT);
  }

  /** True from `webPageDidFail` on. */
  get isFailed() {
    return this.error !== undefined;
  }

  /** True once the page was left. */
  get isLeft() {
    return this.leaveReason !== undefined;
  }

  /** The names of the open scopes other than `document`, in the order they were opened. */
  get openScopeNames() {
    return Array.from(this.scopes.keys());
  }

  /**
   * The open scope `name`, opened on first use; `WEB_PAGE_DOCUMENT` gives `document`. After `endScope` the same name opens a new
   * scope. On a page that was left it gives a scope that has already ended, so a cleanup added to it runs at once.
   */
  scope(name) {
    if (name === WEB_PAGE_DOCUMENT) return this.document;
    const open = this.scopes.get(name);
    if (open !== undefined) return open;
    const scope = new WebPageScope(this, name);
    if (this.isLeft) scope.end();
    else this.scopes.set(name, scope);
    return scope;
  }

  /** Ends the open scope `name`: its cleanups run once, in the order they were added. False for the document scope (it ends with the page) and an unknown name. */
  endScope(name) {
    const scope = this.scopes.get(name);
    if (scope === undefined) return false;
    this.scopes.delete(name);
    scope.end();
    return true;
  }

  /** The page is going away: the named scopes in the order they were opened, the document scope, then the page's teardown blocks. */
  release() {
    while (this.scopes.size > 0) {
      const name = this.scopes.keys().next().value;
      const scope = this.scopes.get(name);
      this.scopes.delete(name);
      scope.end();
    }
    this.document.end();
    this.registry.runDealloc();
  }
}

/** The web page events, in the order a page goes through them. */
const webPageEvents = [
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
 * - `webPageDidCommit`: `pageCommitted`, once per page. The `<web-view>` component has no commit signal: the event never fires unless the app calls it;
 * - `webPageDidFinish`: `pageFinished`, once per page and never after a failure;
 * - `webPageDidFail`: `pageFailed` for the main document, once per page; a failure of a sub-resource is ignored;
 * - `webPageDidLeave`: the page before a new page, and the current page in `destroy`. Right after it the page's scopes end and
 *   the page's teardown blocks run, once.
 *
 * Where blocks go: on a page for that page alone; on the host (`registry`) for every page of this controller; on
 * `LifecycleCenter` for every web view. A same-document change of the address reported through `historyUpdated` does not end
 * the page. It relies on the order in which the web view reports its callbacks.
 */
class WebPageController {
  /** `host`: the object that also receives every page's events, typically the Page; omitted: this controller. */
  constructor(host) {
    this.host = host === undefined ? this : host;
    /** The registry of the host: blocks added here run for the events of every page of this controller. */
    this.registry = LifecycleRegistry.of(this.host);
    /** The page that a failure reported without a start created: only the very next call, a start for the same address, may adopt it. */
    this.adoptNext = undefined;
    this.destroyed = false;
    this.replacing = false;
    this.leaving = 0;
    /** The page that is shown, held strongly here (a registry holds its owner weakly). Index 0 is the blank page before the first load. */
    this.currentPage = this.newPage(0, undefined, false);
  }

  /** True after `destroy`: no page is shown and every later call is ignored. */
  get isDestroyed() {
    return this.destroyed;
  }

  newPage(index, url, isReload) {
    const page = new WebPage(index, url, isReload);
    page.registry.hookInstalled = true;
    page.registry.forwardToHost(this.registry, webPageEvents);
    return page;
  }

  fire(page, event) {
    page.registry.fireAutomatic(event, 'beforeSuper', { webPage: page });
    page.registry.fireAutomatic(event, 'afterSuper', { webPage: page });
  }

  leave(page, reason) {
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
  pageStarted(url) {
    if (this.destroyed || this.replacing) return undefined;
    const before = this.currentPage;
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

  /** The document of the current page is committed. Once per page; `url`, when given, becomes the page's address. False before the first start, for a page that failed, a second time and after `destroy`. */
  pageCommitted(url) {
    const page = this.currentPage;
    this.adoptNext = undefined;
    if (this.destroyed || !page.isStarted || page.isCommitted || page.isFailed) return false;
    page.isCommitted = true;
    if (url !== undefined) page.url = url;
    this.fire(page, LifecycleEvent.webPageDidCommit);
    return true;
  }

  /** The current page finished loading. Once per page. False before the first start, a second time, for a page that failed (the web view reports its error page as finished) and after `destroy`. */
  pageFinished() {
    const page = this.currentPage;
    this.adoptNext = undefined;
    if (page.isFailed) page.failureOver = true;
    if (this.destroyed || !page.isStarted || page.isFinished || page.isFailed) return false;
    page.isFinished = true;
    this.fire(page, LifecycleEvent.webPageDidFinish);
    return true;
  }

  /**
   * A load failed. Only a failure of the main document (`isMainFrame`, true by default) fails the page: `webPageDidFail` fires
   * once, with `WebPage.error`. A failure reported while no load is open (before the first start, or after the current page
   * finished, or after it failed, for another address) belongs to a load whose start was not reported: a new page is started for it first, then that page fails. False
   * for a sub-resource, for a second report of
   * the same failure (the same address, or none) before that load finished, and after `destroy`.
   */
  pageFailed(url, errorCode, description, isMainFrame) {
    this.adoptNext = undefined;
    const main = isMainFrame === undefined ? true : isMainFrame;
    const shown = this.currentPage;
    // A second report of the same failure. A failure for another address is a load whose start was not reported.
    const repeated = shown.isFailed && !shown.failureOver && (url === undefined || url === shown.url || url === shown.error.url);
    if (this.destroyed || !main || repeated) return false;
    let inferred = false;
    if (!shown.isStarted || shown.isFinished || shown.isFailed) {
      if (this.pageStarted(url) === undefined) return false;
      inferred = true;
    }
    // A block of the start may have destroyed the web view: the page is already left, so it does not fail.
    if (this.destroyed) return false;
    const page = this.currentPage;
    if (inferred) this.adoptNext = page;
    page.error = { code: errorCode === undefined ? 0 : errorCode, description, url: url === undefined ? page.url : url };
    this.fire(page, LifecycleEvent.webPageDidFail);
    return true;
  }

  /** The web view updated its history for the current page: `url` becomes the page's address and `isReload` true marks it as a reload. No event fires and the page is not left. */
  historyUpdated(url, isReload) {
    const page = this.currentPage;
    this.adoptNext = undefined;
    if (this.destroyed || !page.isStarted) return;
    if (isReload) page.isReload = true;
    if (url !== undefined) page.url = url;
  }

  /** The web view is destroyed (the page's `onUnload`): the current page is left with `destroyed`. A second call does nothing. */
  destroy() {
    if (this.destroyed) return;
    this.destroyed = true;
    this.leave(this.currentPage, WebPageLeaveReason.destroyed);
  }
}

module.exports = { WebPage, WebPageScope, WebPageController, WebPageLeaveReason, webPageEvents, WEB_PAGE_DOCUMENT };
