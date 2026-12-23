import assert from 'node:assert/strict';
import { afterEach, beforeEach, test } from 'node:test';
import {
  LifecycleCenter, LifecycleEvent, LifecycleRegistry, WebPage, WebPageController, WebPageLeaveReason, webPageEvents,
  WEB_PAGE_DOCUMENT,
} from '../cyldeallocblockexecutor/src/main/ets/index';

let host: object;
let pages: WebPageController;
let log: string[];

beforeEach(() => {
  LifecycleCenter.reset();
  host = {};
  pages = new WebPageController(host);
  log = [];
});
afterEach(() => LifecycleCenter.reset());

const index = (info: { webPage?: unknown }): number | undefined => (info.webPage as WebPage | undefined)?.index;

/** Logs every web page event the host hears as "<event> <page index>". */
function watchHost(): void {
  for (const e of webPageEvents) {
    pages.registry.addLifecycleCallback(e, (owner, _id, info) => {
      assert.equal(owner, host);
      log.push(`${e} ${index(info)}`);
    });
  }
}

/** Adds one cleanup to a named scope, one to the document scope and one teardown block to the page; each logs `tag`. */
function register(page: WebPage, tag: string): void {
  page.scope('widget').addCleanup(() => log.push(`${tag} scope`));
  page.document.addCleanup(() => log.push(`${tag} document`));
  page.registry.addDeallocCallback((owner, _id, info) => log.push(`${tag} page ${owner === page} ${info.isDealloc}`));
}

test('a loaded page fires start, commit and finish in order with the page', () => {
  watchHost();
  const page = pages.pageStarted('https://a.example/')!;
  assert.equal(pages.pageCommitted('https://a.example/'), true);
  assert.equal(pages.pageFinished(), true);
  assert.deepEqual(log, ['webPageDidStart 1', 'webPageDidCommit 1', 'webPageDidFinish 1']);
  assert.equal(pages.currentPage, page);
  assert.equal(page.url, 'https://a.example/');
  assert.ok(page.isStarted && page.isCommitted && page.isFinished && !page.isFailed && !page.isLeft && !page.isReload);
});

test('each event fires beforeSuper then afterSuper on the page, then the host, then the global observers once', () => {
  pages.registry.addLifecycleCallback(LifecycleEvent.webPageDidStart, (_o, _i, i) => log.push(`host ${i.timing} ${i.event}`), { timing: 'beforeSuper' });
  pages.registry.addLifecycleCallback(LifecycleEvent.webPageDidStart, (_o, _i, i) => log.push(`host ${i.timing}`));
  pages.registry.addLifecycleCallback(LifecycleEvent.webPageDidFinish, () => log.push('host finish'));
  LifecycleCenter.addCallback(LifecycleEvent.webPageDidStart, (owner, _i, i) => log.push(`global ${owner === i.webPage}`));
  LifecycleCenter.addCallback(LifecycleEvent.webPageDidFinish, (owner: WebPage) => log.push(`global finish ${owner.index}`));
  const page = pages.pageStarted('https://a.example/')!;
  // A block on the page itself hears only this page; it runs before the host's block.
  page.registry.addLifecycleCallback(LifecycleEvent.webPageDidFinish, (owner, _i, i) => log.push(`page finish ${owner === page} ${i.webPage === page}`));
  pages.pageFinished();
  pages.pageStarted('https://b.example/');
  pages.pageFinished();
  assert.deepEqual(log, [
    'host beforeSuper webPageDidStart', 'host afterSuper', 'global true',
    'page finish true true', 'host finish', 'global finish 1',
    'host beforeSuper webPageDidStart', 'host afterSuper', 'global true',
    'host finish', 'global finish 2',
  ]);
});

test('a navigation leaves the page, runs its blocks once, then starts the next', () => {
  watchHost();
  const first = pages.pageStarted('https://a.example/')!;
  pages.pageFinished();
  register(first, 'a');
  const second = pages.pageStarted('https://b.example/')!;
  assert.deepEqual(log, ['webPageDidStart 1', 'webPageDidFinish 1', 'webPageDidLeave 1', 'a scope', 'a document', 'a page true true', 'webPageDidStart 2']);
  assert.equal(first.leaveReason, WebPageLeaveReason.navigation);
  assert.ok(first.isLeft && first.document.isEnded);
  assert.equal(second.isReload, false);
  assert.equal(second.index, 2);
  log.length = 0;
  pages.pageStarted('https://c.example/');
  pages.destroy();
  assert.deepEqual(log, ['webPageDidLeave 2', 'webPageDidStart 3', 'webPageDidLeave 3']);
});

test('a reload is a new page and runs the page blocks once', () => {
  watchHost();
  const first = pages.pageStarted('https://a.example/')!;
  pages.pageFinished();
  register(first, 'a');
  const second = pages.pageStarted('https://a.example/')!;
  assert.equal(first.leaveReason, WebPageLeaveReason.reload);
  assert.equal(second.isReload, true);
  assert.notEqual(second, first);
  register(second, 'b');
  pages.pageFinished();
  pages.pageStarted('https://a.example/');
  assert.deepEqual(log, [
    'webPageDidStart 1', 'webPageDidFinish 1',
    'webPageDidLeave 1', 'a scope', 'a document', 'a page true true',
    'webPageDidStart 2', 'webPageDidFinish 2',
    'webPageDidLeave 2', 'b scope', 'b document', 'b page true true',
    'webPageDidStart 3',
  ]);
});

test('destroy leaves the page, runs its blocks once and ignores every later call', () => {
  watchHost();
  const page = pages.pageStarted('https://a.example/')!;
  register(page, 'a');
  pages.destroy();
  pages.destroy();
  assert.deepEqual(log, ['webPageDidStart 1', 'webPageDidLeave 1', 'a scope', 'a document', 'a page true true']);
  assert.equal(page.leaveReason, WebPageLeaveReason.destroyed);
  assert.equal(pages.isDestroyed, true);
  log.length = 0;
  assert.equal(pages.pageStarted('https://b.example/'), undefined);
  assert.equal(pages.pageCommitted(), false);
  assert.equal(pages.pageFinished(), false);
  assert.equal(pages.pageFailed('https://b.example/', -2, 'x'), false);
  pages.historyUpdated('https://b.example/', true);
  assert.deepEqual(log, []);
  assert.equal(pages.currentPage, page);
  assert.equal(page.url, 'https://a.example/');
  // Nothing waits any more: a cleanup added now runs at once.
  assert.equal(page.document.addCleanup(() => log.push('late')), 0);
  assert.equal(page.scope('widget').addCleanup(() => log.push('late scope')), 0);
  assert.deepEqual(log, ['late', 'late scope']);
  assert.equal(page.document.cleanupCount, 0);
});

test('the blank page before the first load takes cleanups and is left without an event', () => {
  watchHost();
  const blank = pages.currentPage;
  assert.equal(blank.index, 0);
  assert.equal(blank.isStarted, false);
  assert.equal(pages.pageCommitted(), false);
  assert.equal(pages.pageFinished(), false);
  pages.historyUpdated('https://x.example/');
  assert.equal(blank.url, undefined);
  blank.document.addCleanup(() => log.push('blank document'));
  assert.equal(blank.document.cleanupCount, 1);
  pages.pageStarted('https://a.example/');
  assert.deepEqual(log, ['blank document', 'webPageDidStart 1']);
  assert.equal(blank.leaveReason, WebPageLeaveReason.navigation);
  // Destroyed before any load: the blank page's cleanups run, no event fires.
  const other = new WebPageController();
  other.registry.addLifecycleCallback(LifecycleEvent.webPageDidLeave, () => log.push('never'));
  other.currentPage.document.addCleanup(() => log.push('other blank'));
  log.length = 0;
  other.destroy();
  assert.deepEqual(log, ['other blank']);
});

test('finish fires once per page, and commit too', () => {
  watchHost();
  pages.pageStarted('https://a.example/');
  assert.equal(pages.pageCommitted(), true);
  assert.equal(pages.pageCommitted(), false);
  assert.equal(pages.pageFinished(), true);
  assert.equal(pages.pageFinished(), false);
  assert.deepEqual(log, ['webPageDidStart 1', 'webPageDidCommit 1', 'webPageDidFinish 1']);
});

test('a main document failure fails the page once and the error page never finishes', () => {
  watchHost();
  const page = pages.pageStarted('https://a.example/')!;
  // An image or a frame that failed is not the page.
  assert.equal(pages.pageFailed('https://a.example/logo.png', -6, 'connection', false), false);
  assert.equal(page.isFailed, false);
  assert.equal(pages.pageFailed('https://a.example/', -2, 'host lookup'), true);
  assert.equal(pages.pageFailed('https://a.example/', -2, 'host lookup'), false);
  // The web view reports its error page as committed and finished.
  assert.equal(pages.pageCommitted(), false);
  assert.equal(pages.pageFinished(), false);
  assert.deepEqual(log, ['webPageDidStart 1', 'webPageDidFail 1']);
  assert.deepEqual(page.error, { code: -2, description: 'host lookup', url: 'https://a.example/' });
  assert.ok(page.isFailed && !page.isFinished);
  assert.equal(pages.currentPage, page);
});

test('a failure with no open load starts a new page first', () => {
  watchHost();
  const first = pages.pageStarted('https://a.example/')!;
  pages.pageFinished();
  first.document.addCleanup(() => log.push('a document'));
  // A link to an unreachable host: the failure arrives without a start.
  assert.equal(pages.pageFailed('https://down.example/', -2, 'host lookup'), true);
  const second = pages.currentPage;
  assert.deepEqual(log, ['webPageDidStart 1', 'webPageDidFinish 1', 'webPageDidLeave 1', 'a document', 'webPageDidStart 2', 'webPageDidFail 2']);
  assert.equal(second.index, 2);
  assert.equal(second.url, 'https://down.example/');
  assert.equal(first.leaveReason, WebPageLeaveReason.navigation);
  // Before the first load too.
  const other = new WebPageController();
  assert.equal(other.pageFailed('https://down.example/', -2), true);
  assert.equal(other.currentPage.index, 1);
  assert.equal(other.currentPage.isFailed, true);
});

test('the start of a load that failed first keeps the inferred page', () => {
  watchHost();
  pages.pageStarted('https://a.example/');
  pages.pageFinished();
  // The failure arrives before the start: a page is inferred; the web view's own start for the same address follows.
  assert.equal(pages.pageFailed('https://down.example/', -2, 'host lookup'), true);
  const inferred = pages.currentPage;
  const adopted = pages.pageStarted('https://down.example/');
  assert.equal(adopted, inferred);
  assert.equal(pages.currentPage, inferred);
  assert.equal(inferred.isReload, false);
  // The error page reports "finished": nothing fires after the failure.
  assert.equal(pages.pageFinished(), false);
  assert.deepEqual(log, ['webPageDidStart 1', 'webPageDidFinish 1', 'webPageDidLeave 1', 'webPageDidStart 2', 'webPageDidFail 2']);
  // A retry of the same address after the error page is a new load: a second page, a reload.
  const retry = pages.pageStarted('https://down.example/')!;
  assert.equal(retry.index, 3);
  assert.equal(retry.isReload, true);
});

test('a load after the error page is not swallowed by the inferred page', () => {
  watchHost();
  pages.pageStarted('https://a.example/');
  pages.pageFinished();
  // A late failure for the address that is shown: a page is inferred for it.
  assert.equal(pages.pageFailed('https://a.example/', -2, 'host lookup'), true);
  const failed = pages.currentPage;
  assert.equal(failed.index, 2);
  // The error page shows and finishes; the user then reloads the same address: a new load, not the failed page.
  assert.equal(pages.pageCommitted('https://a.example/'), false);
  assert.equal(pages.pageFinished(), false);
  const reload = pages.pageStarted('https://a.example/')!;
  assert.equal(reload.index, 3);
  assert.equal(reload.isReload, true);
  assert.equal(pages.pageFinished(), true);
  assert.ok(log.includes('webPageDidLeave 2'));
  assert.ok(log.includes('webPageDidStart 3'));
  assert.ok(log.includes('webPageDidFinish 3'));
});

test('a start after the error page finished is a new load, not the inferred page', () => {
  pages.pageStarted('https://a.example/');
  pages.pageFinished();
  assert.equal(pages.pageFailed('https://down.example/', -2, 'host lookup'), true);
  const inferred = pages.currentPage;
  assert.equal(pages.pageFinished(), false); // the error page's finish, before any start
  const next = pages.pageStarted('https://down.example/')!;
  assert.equal(next.index, inferred.index + 1);
  assert.equal(inferred.leaveReason, WebPageLeaveReason.reload);
});

test('a call between the failure and the start ends the chance to adopt the inferred page', () => {
  // A history update, a sub-resource error and a start for another address each make the start a new load.
  const betweens: ((c: WebPageController) => void)[] = [
    (c) => c.historyUpdated('https://down.example/', false),
    (c) => { c.pageFailed('https://down.example/img.png', -2, 'image', false); },
  ];
  for (const between of betweens) {
    const c = new WebPageController();
    c.pageStarted('https://a.example/');
    c.pageFinished();
    assert.equal(c.pageFailed('https://down.example/', -2, 'host lookup'), true);
    const inferred = c.currentPage;
    between(c);
    const next = c.pageStarted('https://down.example/')!;
    assert.equal(next.index, inferred.index + 1);
    assert.equal(inferred.isLeft, true);
  }
  const c = new WebPageController();
  c.pageStarted('https://a.example/');
  c.pageFinished();
  c.pageFailed('https://down.example/', -2);
  const inferred = c.currentPage;
  const other = c.pageStarted('https://other.example/')!;
  assert.equal(other.index, inferred.index + 1);
  assert.equal(inferred.leaveReason, WebPageLeaveReason.navigation);
});

test('destroy inside the start block of an inferred failure does not fail the left page', () => {
  watchHost();
  pages.pageStarted('https://a.example/');
  pages.pageFinished();
  pages.registry.addLifecycleCallback(LifecycleEvent.webPageDidStart, () => pages.destroy());
  assert.equal(pages.pageFailed('https://down.example/', -2, 'host lookup'), false);
  assert.equal(pages.isDestroyed, true);
  assert.equal(log.includes('webPageDidFail 2'), false);
  assert.deepEqual(log, ['webPageDidStart 1', 'webPageDidFinish 1', 'webPageDidLeave 1', 'webPageDidStart 2', 'webPageDidLeave 2']);
});

test('a history update changes the address and does not end the page', () => {
  watchHost();
  const page = pages.pageStarted('https://a.example/start')!;
  page.document.addCleanup(() => log.push('document'));
  // The final address of a redirect, then a fragment and a pushState of the same document.
  pages.historyUpdated('https://a.example/final');
  pages.pageFinished();
  pages.historyUpdated('https://a.example/final#part');
  pages.historyUpdated('https://a.example/other');
  assert.deepEqual(log, ['webPageDidStart 1', 'webPageDidFinish 1']);
  assert.equal(pages.currentPage, page);
  assert.equal(page.url, 'https://a.example/other');
  assert.equal(page.isReload, false);
  assert.equal(page.document.cleanupCount, 1);
  // The web view names a reload.
  pages.historyUpdated('https://a.example/other', true);
  assert.equal(page.isReload, true);
  // A start at the address the page shows now is a reload.
  const next = pages.pageStarted('https://a.example/other')!;
  assert.equal(next.isReload, true);
  assert.equal(page.leaveReason, WebPageLeaveReason.reload);
  assert.deepEqual(log, ['webPageDidStart 1', 'webPageDidFinish 1', 'webPageDidLeave 1', 'document', 'webPageDidStart 2']);
});

test('a redirect reported as a second start is a second page', () => {
  watchHost();
  const first = pages.pageStarted('http://a.example/')!;
  first.document.addCleanup(() => log.push('first document'));
  const second = pages.pageStarted('https://a.example/')!;
  pages.pageFinished();
  pages.pageFinished();
  assert.deepEqual(log, ['webPageDidStart 1', 'webPageDidLeave 1', 'first document', 'webPageDidStart 2', 'webPageDidFinish 2']);
  assert.equal(first.isFinished, false);
  assert.equal(first.leaveReason, WebPageLeaveReason.navigation);
  assert.equal(second.isReload, false);
});

test('named scopes end by hand once and with the page before the document scope', () => {
  const page = pages.pageStarted('https://a.example/')!;
  assert.equal(page.scope(WEB_PAGE_DOCUMENT), page.document);
  assert.equal(page.document.name, 'document');
  assert.equal(page.document.page, page);
  const menu = page.scope('menu');
  assert.equal(page.scope('menu'), menu);
  menu.addCleanup(() => log.push('menu 1'));
  menu.addCleanup(() => log.push('menu 2'));
  page.scope('player').addCleanup(() => log.push('player'));
  page.document.addCleanup(() => log.push('document'));
  assert.deepEqual(page.openScopeNames, ['menu', 'player']);
  // Ended by hand (a script unmounted its component): once, in the order added.
  assert.equal(page.endScope('menu'), true);
  assert.equal(page.endScope('menu'), false);
  assert.equal(menu.isEnded, true);
  assert.deepEqual(log, ['menu 1', 'menu 2']);
  // The same name opens a new scope.
  const again = page.scope('menu');
  assert.notEqual(again, menu);
  again.addCleanup(() => log.push('menu again'));
  // The document scope ends with the page only.
  assert.equal(page.endScope(WEB_PAGE_DOCUMENT), false);
  assert.equal(page.document.isEnded, false);
  log.length = 0;
  pages.pageStarted('https://b.example/');
  assert.deepEqual(log, ['player', 'menu again', 'document']);
  assert.deepEqual(page.openScopeNames, []);
});

test('cleanups replace by key, cancel and count', () => {
  const scope = pages.pageStarted('https://a.example/')!.document;
  scope.addCleanup(() => log.push('old'), 'listener');
  scope.addCleanup(() => log.push('new'), 'listener');
  const id = scope.addCleanup(() => log.push('cancelled by identifier'));
  scope.addCleanup(() => log.push('cancelled by key'), 'timer');
  assert.equal(scope.cleanupCount, 3);
  assert.equal(scope.cancelCleanup({ identifier: id }), true);
  assert.equal(scope.cancelCleanup({ key: 'timer' }), true);
  assert.equal(scope.cancelCleanup({ identifier: id }), false);
  assert.equal(scope.cleanupCount, 1);
  pages.destroy();
  assert.deepEqual(log, ['new']);
  assert.equal(scope.cancelCleanup({ key: 'listener' }), false);
});

test('a cleanup added while the page is leaving still runs once', () => {
  const page = pages.pageStarted('https://a.example/')!;
  pages.registry.addLifecycleCallback(LifecycleEvent.webPageDidLeave, (_o, _i, info) => {
    // The leave reason is set, the scopes are still open.
    const p = info.webPage as WebPage;
    log.push(`leave ${p.leaveReason} ${p.document.isEnded}`);
    p.document.addCleanup(() => log.push('added in leave'));
  });
  page.document.addCleanup(() => {
    log.push('document');
    page.document.addCleanup(() => log.push('added in teardown'));
  });
  pages.destroy();
  assert.deepEqual(log, ['leave destroyed false', 'document', 'added in teardown', 'added in leave']);
});

test('destroy inside a leave block leaves the page only once', () => {
  const page = pages.pageStarted('https://a.example/')!;
  pages.registry.addLifecycleCallback(LifecycleEvent.webPageDidLeave, (_o, _i, info) => {
    log.push(`leave ${(info.webPage as WebPage).leaveReason}`);
    pages.destroy();
  });
  page.document.addCleanup(() => log.push('document'));
  assert.equal(pages.pageStarted('https://b.example/'), undefined);
  assert.equal(page.leaveReason, WebPageLeaveReason.navigation);
  assert.deepEqual(log, ['leave navigation', 'document']);
});

test('a page started by a leave block gets its own leave before the page that was asked for', () => {
  watchHost();
  pages.pageStarted('https://a.example/');
  let nested = 0;
  pages.registry.addLifecycleCallback(LifecycleEvent.webPageDidLeave, (_o, _i, info) => {
    if (info.timing !== 'afterSuper' || nested++ > 0) return;
    pages.pageStarted('https://login.example/')!.document.addCleanup(() => log.push('login document'));
  });
  const page = pages.pageStarted('https://b.example/')!;
  assert.deepEqual(log, ['webPageDidStart 1', 'webPageDidLeave 1', 'webPageDidStart 2', 'webPageDidLeave 2', 'login document', 'webPageDidStart 3']);
  assert.equal(pages.currentPage, page);
  assert.equal(page.index, 3);
});

test('a leave block that starts a page on every leave does not loop', () => {
  watchHost();
  pages.pageStarted('https://a.example/');
  let calls = 0;
  pages.registry.addLifecycleCallback(LifecycleEvent.webPageDidLeave, (_o, _i, info) => {
    // The bound of 10 only keeps a wrong fix from hanging the test.
    if (info.timing !== 'afterSuper' || ++calls > 10) return;
    pages.pageStarted('https://login.example/');
  });
  const page = pages.pageStarted('https://b.example/')!;
  assert.equal(calls, 2);
  assert.deepEqual(log, ['webPageDidStart 1', 'webPageDidLeave 1', 'webPageDidStart 2', 'webPageDidLeave 2', 'webPageDidStart 3']);
  assert.equal(pages.currentPage, page);
});

test('a leave block that always starts a page: no index twice, every page left once, every cleanup once', () => {
  const started: number[] = [];
  const left: number[] = [];
  const cleaned: number[] = [];
  // The bound only keeps a wrong implementation from hanging the test.
  let calls = 0;
  const again = () => { if (++calls < 100) pages.pageStarted('https://login.example/'); };
  pages.registry.addLifecycleCallback(LifecycleEvent.webPageDidStart, (_o, _i, info) => {
    if (info.timing !== 'afterSuper') return;
    const page = (info.webPage as WebPage);
    started.push(page.index);
    page.document.addCleanup(() => {
      cleaned.push(page.index);
    });
  });
  pages.registry.addLifecycleCallback(LifecycleEvent.webPageDidLeave, (_o, _i, info) => {
    if (info.timing !== 'afterSuper') return;
    left.push((info.webPage as WebPage).index);
    again();
  });
  for (const url of ['a', 'b', 'b', 'c']) pages.pageStarted(`https://${url}.example/`);
  pages.destroy();
  assert.ok(calls < 100);
  assert.equal(new Set(started).size, started.length, `indexes ${started}`);
  assert.deepEqual([...left].sort((x, y) => x - y), [...started].sort((x, y) => x - y));
  assert.deepEqual([...cleaned].sort((x, y) => x - y), [...started].sort((x, y) => x - y));
});

test('a cleanup that always starts a page: no index twice, every page left once, every cleanup once', () => {
  const started: number[] = [];
  const left: number[] = [];
  const cleaned: number[] = [];
  // The bound only keeps a wrong implementation from hanging the test.
  let calls = 0;
  const again = () => { if (++calls < 100) pages.pageStarted('https://login.example/'); };
  pages.registry.addLifecycleCallback(LifecycleEvent.webPageDidStart, (_o, _i, info) => {
    if (info.timing !== 'afterSuper') return;
    const page = (info.webPage as WebPage);
    started.push(page.index);
    page.document.addCleanup(() => {
      cleaned.push(page.index);
      again();
    });
  });
  pages.registry.addLifecycleCallback(LifecycleEvent.webPageDidLeave, (_o, _i, info) => {
    if (info.timing === 'afterSuper') left.push((info.webPage as WebPage).index);
  });
  for (const url of ['a', 'b', 'b', 'c']) pages.pageStarted(`https://${url}.example/`);
  pages.destroy();
  assert.ok(calls < 100);
  assert.equal(new Set(started).size, started.length, `indexes ${started}`);
  assert.deepEqual([...left].sort((x, y) => x - y), [...started].sort((x, y) => x - y));
  assert.deepEqual([...cleaned].sort((x, y) => x - y), [...started].sort((x, y) => x - y));
});

const onLeave = (body: (info: { webPage?: unknown }) => void) =>
  pages.registry.addLifecycleCallback(LifecycleEvent.webPageDidLeave, (_o, _i, info) => {
    if (info.timing === 'afterSuper') body(info);
  });

test('two leave blocks that each start a page do not recurse', () => {
  watchHost();
  pages.pageStarted('https://a.example/');
  let calls = 0;
  const start = () => { if (++calls < 50) pages.pageStarted('https://login.example/'); };
  onLeave(start);
  pages.registry.addLifecycleCallback(LifecycleEvent.webPageDidLeave, (_o, _i, info) => { if (info.timing === 'afterSuper') start(); });
  const page = pages.pageStarted('https://b.example/')!;
  assert.ok(calls < 50);
  assert.deepEqual(log, ['webPageDidStart 1', 'webPageDidLeave 1', 'webPageDidStart 2', 'webPageDidLeave 2', 'webPageDidStart 3', 'webPageDidLeave 3', 'webPageDidStart 4']);
  assert.equal(pages.currentPage, page);
});

test('the page a leave block started is left for a navigation', () => {
  pages.pageStarted('https://a.example/');
  const reasons: Array<string | undefined> = [];
  let nested = 0;
  onLeave((info) => {
    reasons.push((info.webPage as WebPage).leaveReason);
    if (nested++ === 0) pages.pageStarted('https://b.example/');
  });
  pages.pageStarted('https://b.example/');
  assert.deepEqual(reasons, ['navigation', 'navigation']);
});

test('a leave block that throws keeps the cleanups and does not block later pages', () => {
  const cleaned: number[] = [];
  const first = pages.pageStarted('https://a.example/')!;
  first.document.addCleanup(() => cleaned.push(1));
  let calls = 0;
  onLeave(() => {
    if (++calls === 1) pages.pageStarted('https://login.example/')!.document.addCleanup(() => cleaned.push(2));
    else if (calls === 2) throw new Error('boom');
  });
  assert.throws(() => pages.pageStarted('https://b.example/'), /boom/);
  assert.deepEqual(cleaned, [1, 2]);
  assert.ok(pages.pageStarted('https://c.example/'));
});

test('destroy inside the second leave ends it', () => {
  const cleaned: number[] = [];
  pages.pageStarted('https://a.example/');
  let calls = 0;
  onLeave(() => {
    if (++calls === 1) pages.pageStarted('https://login.example/')!.document.addCleanup(() => cleaned.push(2));
    else pages.destroy();
  });
  assert.equal(pages.pageStarted('https://b.example/'), undefined);
  assert.equal(calls, 2);
  assert.deepEqual(cleaned, [2]);
});

test('a failure for either address of a failed page is the same failure', () => {
  pages.pageStarted('http://a.example/');
  assert.equal(pages.pageFailed('https://a.example/', -1, 'x'), true);
  assert.equal(pages.pageFailed('http://a.example/', -1, 'x'), false);
  assert.equal(pages.pageFailed('https://a.example/', -1, 'x'), false);
  assert.equal(pages.currentPage.index, 1);
});

test('a failure after the failed page finished is a new page', () => {
  watchHost();
  pages.pageStarted('https://a.example/');
  assert.equal(pages.pageFailed('https://a.example/', -1, 'x'), true);
  assert.equal(pages.pageFinished(), false);
  assert.equal(pages.pageFailed('https://a.example/', -1, 'x'), true);
  assert.deepEqual(log, ['webPageDidStart 1', 'webPageDidFail 1', 'webPageDidLeave 1', 'webPageDidStart 2', 'webPageDidFail 2']);
});

test('without a host the controller is the owner and two controllers stay apart', () => {
  const a = new WebPageController();
  const b = new WebPageController();
  a.registry.addLifecycleCallback(LifecycleEvent.webPageDidStart, (owner) => log.push(`a ${owner === a}`));
  b.registry.addLifecycleCallback(LifecycleEvent.webPageDidStart, (owner) => log.push(`b ${owner === b}`));
  a.pageStarted('https://a.example/');
  assert.deepEqual(log, ['a true']);
  assert.equal(LifecycleRegistry.of(a), a.registry);
  assert.equal(LifecycleRegistry.of(host), pages.registry);
});

test('the web page events are the last five names of LifecycleEvent', () => {
  const names = Object.keys(LifecycleEvent);
  assert.equal(names[names.length - 6], 'didTouchOutside');
  assert.deepEqual([...webPageEvents], names.slice(-5));
});

test('after a failed page, a failure for another address with no start is a page of its own', () => {
  const pages = new WebPageController();
  pages.pageStarted('https://a.example/');
  assert.equal(pages.pageFailed('https://a.example/', -2), true);
  assert.equal(pages.pageFailed('https://a.example/', -2), false);
  assert.equal(pages.pageFailed(undefined, -2), false);
  assert.equal(pages.pageFailed('https://b.example/', -3), true);
  assert.equal(pages.currentPage.index, 2);
  assert.equal(pages.currentPage.url, 'https://b.example/');
  assert.equal(pages.pageStarted('https://b.example/'), pages.currentPage);
  assert.equal(pages.currentPage.index, 2);
});

test('a torn-down target of a page\'s own forward hears nothing', () => {
  pages.pageStarted('https://a.example/');
  const owner = {};
  const other = LifecycleRegistry.of(owner);
  for (const e of webPageEvents) other.addLifecycleCallback(e, () => { log.push(e); });
  pages.currentPage.registry.forwardLifecycleEvents(other);
  other.runDealloc();
  pages.pageFinished();
  pages.pageStarted('https://b.example/');
  assert.deepEqual(log, []);
});

test('a throw from a leave within a leave does not block the next start', () => {
  pages.pageStarted('https://a.example/');
  onLeave((info) => { if ((info.webPage as WebPage).index === 1) pages.pageStarted('https://login.example/'); });
  onLeave((info) => {
    if ((info.webPage as WebPage).index === 1) pages.pageStarted('https://other.example/');
    if ((info.webPage as WebPage).index === 2) throw new Error('boom');
  });
  assert.throws(() => pages.pageStarted('https://b.example/'), /boom/);
  assert.equal(pages.pageStarted('https://c.example/')!.url, 'https://c.example/');
});

test('a throw from the leave of a page a leave block started does not block the next start', () => {
  pages.pageStarted('https://a.example/');
  onLeave((info) => {
    if ((info.webPage as WebPage).index === 1) pages.pageStarted('https://login.example/');
    if ((info.webPage as WebPage).index === 2) throw new Error('boom');
  });
  assert.throws(() => pages.pageStarted('https://b.example/'), /boom/);
  assert.equal(pages.pageStarted('https://c.example/')!.url, 'https://c.example/');
});

test('after a cleanup threw, a page a later leave block starts is not dropped', () => {
  pages.pageStarted('https://a.example/')!.document.addCleanup(() => { throw new Error('boom'); });
  assert.throws(() => pages.pageStarted('https://b.example/'), /boom/);
  pages.pageStarted('https://c.example/');
  onLeave((info) => { if ((info.webPage as WebPage).index === 2) pages.pageStarted('https://login.example/'); });
  assert.equal(pages.pageStarted('https://d.example/')!.index, 4);
});
