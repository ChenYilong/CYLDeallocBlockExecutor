import 'package:cyl_dealloc_block_executor/cyl_dealloc_block_executor.dart';
import 'package:flutter_test/flutter_test.dart';

class Host {}

int? _index(LifecycleInfo info) => (info.webPage as WebPage?)?.index;

void main() {
  late Host host;
  late WebPageController pages;
  late List<String> log;

  setUp(() {
    LifecycleCenter.reset();
    host = Host();
    pages = WebPageController(host: host);
    log = [];
  });
  tearDown(LifecycleCenter.reset);

  /// Logs every web page event the host hears as "<event> <page index>".
  void watchHost() {
    for (final e in WebPageController.events) {
      pages.registry.addLifecycleCallback<Host>(e, (owner, id, info) {
        expect(owner, same(host));
        log.add('${e.name} ${_index(info)}');
      });
    }
  }

  /// Adds one cleanup to a named scope, one to the document scope and one teardown block to the page; each logs [tag].
  void register(WebPage page, String tag) {
    page.scope('widget').addCleanup(() => log.add('$tag scope'));
    page.document.addCleanup(() => log.add('$tag document'));
    page.registry.addDeallocCallback<WebPage>(
        (owner, id, info) => log.add('$tag page ${identical(owner, page)} ${info.isDealloc}'));
  }

  test('a loaded page fires start, commit and finish in order with the page', () {
    watchHost();
    final page = pages.pageStarted('https://a.example/')!;
    expect(pages.pageCommitted('https://a.example/'), isTrue);
    expect(pages.pageFinished(), isTrue);
    expect(log, ['webPageDidStart 1', 'webPageDidCommit 1', 'webPageDidFinish 1']);
    expect(pages.currentPage, same(page));
    expect(page.url, 'https://a.example/');
    expect(page.isStarted && page.isCommitted && page.isFinished, isTrue);
    expect(page.isFailed || page.isLeft || page.isReload, isFalse);
  });

  test('each event fires beforeSuper then afterSuper on the page, then the host, then the global observers once', () {
    pages.registry.addLifecycleCallback<Host>(LifecycleEvent.webPageDidStart,
        (o, id, i) => log.add('host ${i.timing.name} ${i.event!.name}'),
        timing: LifecycleTiming.beforeSuper);
    pages.registry.addLifecycleCallback<Host>(
        LifecycleEvent.webPageDidStart, (o, id, i) => log.add('host ${i.timing.name}'));
    pages.registry.addLifecycleCallback<Host>(
        LifecycleEvent.webPageDidFinish, (o, id, i) => log.add('host finish'));
    LifecycleCenter.addCallback<Object>(LifecycleEvent.webPageDidStart,
        (o, id, i) => log.add('global ${identical(o, i.webPage)}'));
    LifecycleCenter.addCallback<WebPage>(LifecycleEvent.webPageDidFinish,
        (o, id, i) => log.add('global finish ${o.index}'));
    final page = pages.pageStarted('https://a.example/')!;
    // A block on the page itself hears only this page; it runs before the host's block.
    page.registry.addLifecycleCallback<WebPage>(
        LifecycleEvent.webPageDidFinish,
        (o, id, i) => log.add('page finish ${identical(o, page)} ${identical(i.webPage, page)}'));
    pages.pageFinished();
    pages.pageStarted('https://b.example/');
    pages.pageFinished();
    expect(log, [
      'host beforeSuper webPageDidStart', 'host afterSuper', 'global true',
      'page finish true true', 'host finish', 'global finish 1',
      'host beforeSuper webPageDidStart', 'host afterSuper', 'global true',
      'host finish', 'global finish 2',
    ]);
  });

  test('a navigation leaves the page, runs its blocks once, then starts the next', () {
    watchHost();
    final first = pages.pageStarted('https://a.example/')!;
    pages.pageFinished();
    register(first, 'a');
    final second = pages.pageStarted('https://b.example/')!;
    expect(log, [
      'webPageDidStart 1', 'webPageDidFinish 1', 'webPageDidLeave 1',
      'a scope', 'a document', 'a page true true', 'webPageDidStart 2',
    ]);
    expect(first.leaveReason, WebPageLeaveReason.navigation);
    expect(first.isLeft && first.document.isEnded, isTrue);
    expect(second.isReload, isFalse);
    expect(second.index, 2);
    log.clear();
    pages.pageStarted('https://c.example/');
    pages.destroy();
    expect(log, ['webPageDidLeave 2', 'webPageDidStart 3', 'webPageDidLeave 3']);
  });

  test('a reload is a new page and runs the page blocks once', () {
    watchHost();
    final first = pages.pageStarted('https://a.example/')!;
    pages.pageFinished();
    register(first, 'a');
    final second = pages.pageStarted('https://a.example/')!;
    expect(first.leaveReason, WebPageLeaveReason.reload);
    expect(second.isReload, isTrue);
    expect(second, isNot(same(first)));
    register(second, 'b');
    pages.pageFinished();
    pages.pageStarted('https://a.example/');
    expect(log, [
      'webPageDidStart 1', 'webPageDidFinish 1',
      'webPageDidLeave 1', 'a scope', 'a document', 'a page true true',
      'webPageDidStart 2', 'webPageDidFinish 2',
      'webPageDidLeave 2', 'b scope', 'b document', 'b page true true',
      'webPageDidStart 3',
    ]);
  });

  test('destroy leaves the page, runs its blocks once and ignores every later call', () {
    watchHost();
    final page = pages.pageStarted('https://a.example/')!;
    register(page, 'a');
    pages.destroy();
    pages.destroy();
    expect(log, ['webPageDidStart 1', 'webPageDidLeave 1', 'a scope', 'a document', 'a page true true']);
    expect(page.leaveReason, WebPageLeaveReason.destroyed);
    expect(pages.isDestroyed, isTrue);
    log.clear();
    expect(pages.pageStarted('https://b.example/'), isNull);
    expect(pages.pageCommitted(), isFalse);
    expect(pages.pageFinished(), isFalse);
    expect(pages.pageFailed(url: 'https://b.example/', errorCode: -2, description: 'x'), isFalse);
    pages.historyUpdated('https://b.example/', isReload: true);
    expect(log, isEmpty);
    expect(pages.currentPage, same(page));
    expect(page.url, 'https://a.example/');
    // Nothing waits any more: a cleanup added now runs at once.
    expect(page.document.addCleanup(() => log.add('late')), 0);
    expect(page.scope('widget').addCleanup(() => log.add('late scope')), 0);
    expect(log, ['late', 'late scope']);
    expect(page.document.cleanupCount, 0);
  });

  test('the blank page before the first load takes cleanups and is left without an event', () {
    watchHost();
    final blank = pages.currentPage;
    expect(blank.index, 0);
    expect(blank.isStarted, isFalse);
    expect(pages.pageCommitted(), isFalse);
    expect(pages.pageFinished(), isFalse);
    pages.historyUpdated('https://x.example/');
    expect(blank.url, isNull);
    blank.document.addCleanup(() => log.add('blank document'));
    expect(blank.document.cleanupCount, 1);
    pages.pageStarted('https://a.example/');
    expect(log, ['blank document', 'webPageDidStart 1']);
    expect(blank.leaveReason, WebPageLeaveReason.navigation);
    // Destroyed before any load: the blank page's cleanups run, no event fires.
    final other = WebPageController();
    other.registry.addLifecycleCallback<WebPageController>(
        LifecycleEvent.webPageDidLeave, (o, id, i) => log.add('never'));
    other.currentPage.document.addCleanup(() => log.add('other blank'));
    log.clear();
    other.destroy();
    expect(log, ['other blank']);
  });

  test('finish fires once per page, and commit too', () {
    watchHost();
    pages.pageStarted('https://a.example/');
    expect(pages.pageCommitted(), isTrue);
    expect(pages.pageCommitted(), isFalse);
    expect(pages.pageFinished(), isTrue);
    expect(pages.pageFinished(), isFalse);
    expect(log, ['webPageDidStart 1', 'webPageDidCommit 1', 'webPageDidFinish 1']);
  });

  test('a main document failure fails the page once and the error page never finishes', () {
    watchHost();
    final page = pages.pageStarted('https://a.example/')!;
    // An image or a frame that failed is not the page.
    expect(
        pages.pageFailed(
            url: 'https://a.example/logo.png', errorCode: -6, description: 'connection', isMainFrame: false),
        isFalse);
    expect(page.isFailed, isFalse);
    expect(pages.pageFailed(url: 'https://a.example/', errorCode: -2, description: 'host lookup'), isTrue);
    expect(pages.pageFailed(url: 'https://a.example/', errorCode: -2, description: 'host lookup'), isFalse);
    // The web view reports its error page as committed and finished.
    expect(pages.pageCommitted(), isFalse);
    expect(pages.pageFinished(), isFalse);
    expect(log, ['webPageDidStart 1', 'webPageDidFail 1']);
    expect(page.error, const WebPageError(-2, 'host lookup', 'https://a.example/'));
    expect(page.isFailed && !page.isFinished, isTrue);
    expect(pages.currentPage, same(page));
  });

  test('a failure with no open load starts a new page first', () {
    watchHost();
    final first = pages.pageStarted('https://a.example/')!;
    pages.pageFinished();
    first.document.addCleanup(() => log.add('a document'));
    // A link to an unreachable host: the failure arrives without a start.
    expect(pages.pageFailed(url: 'https://down.example/', errorCode: -2, description: 'host lookup'), isTrue);
    final second = pages.currentPage;
    expect(log, [
      'webPageDidStart 1', 'webPageDidFinish 1', 'webPageDidLeave 1', 'a document',
      'webPageDidStart 2', 'webPageDidFail 2',
    ]);
    expect(second.index, 2);
    expect(second.url, 'https://down.example/');
    expect(first.leaveReason, WebPageLeaveReason.navigation);
    // Before the first load too.
    final other = WebPageController();
    expect(other.pageFailed(url: 'https://down.example/', errorCode: -2), isTrue);
    expect(other.currentPage.index, 1);
    expect(other.currentPage.isFailed, isTrue);
  });

  test('the start of a load that failed first keeps the inferred page', () {
    watchHost();
    pages.pageStarted('https://a.example/');
    pages.pageFinished();
    // The failure arrives before the start: a page is inferred; the web view's own start for the same address follows.
    expect(pages.pageFailed(url: 'https://down.example/', errorCode: -2, description: 'host lookup'), isTrue);
    final inferred = pages.currentPage;
    final adopted = pages.pageStarted('https://down.example/');
    expect(adopted, same(inferred));
    expect(pages.currentPage, same(inferred));
    expect(inferred.isReload, isFalse);
    // The error page reports "finished": nothing fires after the failure.
    expect(pages.pageFinished(), isFalse);
    expect(log, ['webPageDidStart 1', 'webPageDidFinish 1', 'webPageDidLeave 1', 'webPageDidStart 2', 'webPageDidFail 2']);
    // A retry of the same address after the error page is a new load: a second page, a reload.
    final retry = pages.pageStarted('https://down.example/')!;
    expect(retry.index, 3);
    expect(retry.isReload, isTrue);
  });

  test('a load after the error page is not swallowed by the inferred page', () {
    watchHost();
    pages.pageStarted('https://a.example/');
    pages.pageFinished();
    // A late failure for the address that is shown: a page is inferred for it.
    expect(pages.pageFailed(url: 'https://a.example/', errorCode: -2, description: 'host lookup'), isTrue);
    expect(pages.currentPage.index, 2);
    // The error page shows and finishes; the user then reloads the same address: a new load, not the failed page.
    expect(pages.pageCommitted('https://a.example/'), isFalse);
    expect(pages.pageFinished(), isFalse);
    final reload = pages.pageStarted('https://a.example/')!;
    expect(reload.index, 3);
    expect(reload.isReload, isTrue);
    expect(pages.pageFinished(), isTrue);
    expect(log, containsAll(['webPageDidLeave 2', 'webPageDidStart 3', 'webPageDidFinish 3']));
  });

  test('a start after the error page finished is a new load, not the inferred page', () {
    pages.pageStarted('https://a.example/');
    pages.pageFinished();
    expect(pages.pageFailed(url: 'https://down.example/', errorCode: -2, description: 'host lookup'), isTrue);
    final inferred = pages.currentPage;
    expect(pages.pageFinished(), isFalse); // the error page's finish, before any start
    final next = pages.pageStarted('https://down.example/')!;
    expect(next.index, inferred.index + 1);
    expect(inferred.leaveReason, WebPageLeaveReason.reload);
  });

  test('a call between the failure and the start ends the chance to adopt the inferred page', () {
    // A history update, a sub-resource error and a start for another address each make the start a new load.
    final betweens = <void Function(WebPageController)>[
      (c) => c.historyUpdated('https://down.example/'),
      (c) => c.pageFailed(url: 'https://down.example/img.png', errorCode: -2, description: 'image', isMainFrame: false),
    ];
    for (final between in betweens) {
      final c = WebPageController();
      c.pageStarted('https://a.example/');
      c.pageFinished();
      expect(c.pageFailed(url: 'https://down.example/', errorCode: -2, description: 'host lookup'), isTrue);
      final inferred = c.currentPage;
      between(c);
      final next = c.pageStarted('https://down.example/')!;
      expect(next.index, inferred.index + 1);
      expect(inferred.isLeft, isTrue);
    }
    final c = WebPageController();
    c.pageStarted('https://a.example/');
    c.pageFinished();
    c.pageFailed(url: 'https://down.example/', errorCode: -2);
    final inferred = c.currentPage;
    final other = c.pageStarted('https://other.example/')!;
    expect(other.index, inferred.index + 1);
    expect(inferred.leaveReason, WebPageLeaveReason.navigation);
  });

  test('destroy inside the start block of an inferred failure does not fail the left page', () {
    watchHost();
    pages.pageStarted('https://a.example/');
    pages.pageFinished();
    pages.registry.addLifecycleCallback<Host>(LifecycleEvent.webPageDidStart, (o, id, i) => pages.destroy());
    expect(pages.pageFailed(url: 'https://down.example/', errorCode: -2, description: 'host lookup'), isFalse);
    expect(pages.isDestroyed, isTrue);
    expect(log.contains('webPageDidFail 2'), isFalse);
    expect(log, ['webPageDidStart 1', 'webPageDidFinish 1', 'webPageDidLeave 1', 'webPageDidStart 2', 'webPageDidLeave 2']);
  });

  test('a history update changes the address and does not end the page', () {
    watchHost();
    final page = pages.pageStarted('https://a.example/start')!;
    page.document.addCleanup(() => log.add('document'));
    // The final address of a redirect, then a fragment and a pushState of the same document.
    pages.historyUpdated('https://a.example/final');
    pages.pageFinished();
    pages.historyUpdated('https://a.example/final#part');
    pages.historyUpdated('https://a.example/other');
    expect(log, ['webPageDidStart 1', 'webPageDidFinish 1']);
    expect(pages.currentPage, same(page));
    expect(page.url, 'https://a.example/other');
    expect(page.isReload, isFalse);
    expect(page.document.cleanupCount, 1);
    // The web view names a reload.
    pages.historyUpdated('https://a.example/other', isReload: true);
    expect(page.isReload, isTrue);
    // A start at the address the page shows now is a reload.
    final next = pages.pageStarted('https://a.example/other')!;
    expect(next.isReload, isTrue);
    expect(page.leaveReason, WebPageLeaveReason.reload);
    expect(log, ['webPageDidStart 1', 'webPageDidFinish 1', 'webPageDidLeave 1', 'document', 'webPageDidStart 2']);
  });

  test('a redirect reported as a second start is a second page', () {
    watchHost();
    final first = pages.pageStarted('http://a.example/')!;
    first.document.addCleanup(() => log.add('first document'));
    final second = pages.pageStarted('https://a.example/')!;
    pages.pageFinished();
    pages.pageFinished();
    expect(log, ['webPageDidStart 1', 'webPageDidLeave 1', 'first document', 'webPageDidStart 2', 'webPageDidFinish 2']);
    expect(first.isFinished, isFalse);
    expect(first.leaveReason, WebPageLeaveReason.navigation);
    expect(second.isReload, isFalse);
  });

  test('named scopes end by hand once and with the page before the document scope', () {
    final page = pages.pageStarted('https://a.example/')!;
    expect(page.scope(webPageDocumentScope), same(page.document));
    expect(page.document.name, 'document');
    expect(page.document.page, same(page));
    final menu = page.scope('menu');
    expect(page.scope('menu'), same(menu));
    menu.addCleanup(() => log.add('menu 1'));
    menu.addCleanup(() => log.add('menu 2'));
    page.scope('player').addCleanup(() => log.add('player'));
    page.document.addCleanup(() => log.add('document'));
    expect(page.openScopeNames, ['menu', 'player']);
    // Ended by hand (a script unmounted its component): once, in the order added.
    expect(page.endScope('menu'), isTrue);
    expect(page.endScope('menu'), isFalse);
    expect(menu.isEnded, isTrue);
    expect(log, ['menu 1', 'menu 2']);
    // The same name opens a new scope.
    final again = page.scope('menu');
    expect(again, isNot(same(menu)));
    again.addCleanup(() => log.add('menu again'));
    // The document scope ends with the page only.
    expect(page.endScope(webPageDocumentScope), isFalse);
    expect(page.document.isEnded, isFalse);
    log.clear();
    pages.pageStarted('https://b.example/');
    expect(log, ['player', 'menu again', 'document']);
    expect(page.openScopeNames, isEmpty);
  });

  test('cleanups replace by key, cancel and count', () {
    final scope = pages.pageStarted('https://a.example/')!.document;
    scope.addCleanup(() => log.add('old'), key: 'listener');
    scope.addCleanup(() => log.add('new'), key: 'listener');
    final id = scope.addCleanup(() => log.add('cancelled by identifier'));
    scope.addCleanup(() => log.add('cancelled by key'), key: 'timer');
    expect(scope.cleanupCount, 3);
    expect(scope.cancelCleanup(identifier: id), isTrue);
    expect(scope.cancelCleanup(key: 'timer'), isTrue);
    expect(scope.cancelCleanup(identifier: id), isFalse);
    expect(scope.cleanupCount, 1);
    pages.destroy();
    expect(log, ['new']);
    expect(scope.cancelCleanup(key: 'listener'), isFalse);
  });

  test('a cleanup added while the page is leaving still runs once', () {
    final page = pages.pageStarted('https://a.example/')!;
    pages.registry.addLifecycleCallback<Host>(LifecycleEvent.webPageDidLeave, (o, id, info) {
      // The leave reason is set, the scopes are still open.
      final p = info.webPage as WebPage;
      log.add('leave ${p.leaveReason!.name} ${p.document.isEnded}');
      p.document.addCleanup(() => log.add('added in leave'));
    });
    page.document.addCleanup(() {
      log.add('document');
      page.document.addCleanup(() => log.add('added in teardown'));
    });
    pages.destroy();
    expect(log, ['leave destroyed false', 'document', 'added in teardown', 'added in leave']);
  });

  test('destroy inside a leave block leaves the page only once', () {
    final page = pages.pageStarted('https://a.example/')!;
    pages.registry.addLifecycleCallback<Host>(LifecycleEvent.webPageDidLeave, (o, id, info) {
      log.add('leave ${(info.webPage as WebPage).leaveReason!.name}');
      pages.destroy();
    });
    page.document.addCleanup(() => log.add('document'));
    expect(pages.pageStarted('https://b.example/'), isNull);
    expect(page.leaveReason, WebPageLeaveReason.navigation);
    expect(log, ['leave navigation', 'document']);
  });

  test('a page started by a leave block gets its own leave before the page that was asked for', () {
    watchHost();
    pages.pageStarted('https://a.example/');
    var nested = 0;
    pages.registry.addLifecycleCallback<Host>(LifecycleEvent.webPageDidLeave, (o, id, info) {
      if (info.timing != LifecycleTiming.afterSuper || nested++ > 0) return;
      pages.pageStarted('https://login.example/')!.document.addCleanup(() => log.add('login document'));
    });
    final page = pages.pageStarted('https://b.example/')!;
    expect(log, ['webPageDidStart 1', 'webPageDidLeave 1', 'webPageDidStart 2', 'webPageDidLeave 2', 'login document', 'webPageDidStart 3']);
    expect(pages.currentPage, same(page));
    expect(page.index, 3);
  });

  test('a leave block that starts a page on every leave does not loop', () {
    watchHost();
    pages.pageStarted('https://a.example/');
    var calls = 0;
    pages.registry.addLifecycleCallback<Host>(LifecycleEvent.webPageDidLeave, (o, id, info) {
      // The bound of 10 only keeps a wrong fix from hanging the test.
      if (info.timing != LifecycleTiming.afterSuper || ++calls > 10) return;
      pages.pageStarted('https://login.example/');
    });
    final page = pages.pageStarted('https://b.example/')!;
    expect(calls, 2);
    expect(log, ['webPageDidStart 1', 'webPageDidLeave 1', 'webPageDidStart 2', 'webPageDidLeave 2', 'webPageDidStart 3']);
    expect(pages.currentPage, same(page));
  });

  test('a leave block that always starts a page: no index twice, every page left once, every cleanup once', () {
    final started = <int>[], left = <int>[], cleaned = <int>[];
    // The bound only keeps a wrong implementation from hanging the test.
    var calls = 0;
    void again() {
      if (++calls < 100) pages.pageStarted('https://login.example/');
    }

    pages.registry.addLifecycleCallback<Host>(LifecycleEvent.webPageDidStart, (o, id, info) {
      if (info.timing != LifecycleTiming.afterSuper) return;
      final page = info.webPage as WebPage;
      started.add(page.index);
      page.document.addCleanup(() {
        cleaned.add(page.index);
      });
    });
    pages.registry.addLifecycleCallback<Host>(LifecycleEvent.webPageDidLeave, (o, id, info) {
      if (info.timing != LifecycleTiming.afterSuper) return;
      left.add((info.webPage as WebPage).index);
      again();
    });
    for (final url in ['a', 'b', 'b', 'c']) {
      pages.pageStarted('https://$url.example/');
    }
    pages.destroy();
    expect(calls, lessThan(100));
    expect(started.toSet().length, started.length, reason: 'indexes $started');
    expect(left..sort(), [...started]..sort());
    expect(cleaned..sort(), [...started]..sort());
  });

  test('a cleanup that always starts a page: no index twice, every page left once, every cleanup once', () {
    final started = <int>[], left = <int>[], cleaned = <int>[];
    // The bound only keeps a wrong implementation from hanging the test.
    var calls = 0;
    void again() {
      if (++calls < 100) pages.pageStarted('https://login.example/');
    }

    pages.registry.addLifecycleCallback<Host>(LifecycleEvent.webPageDidStart, (o, id, info) {
      if (info.timing != LifecycleTiming.afterSuper) return;
      final page = info.webPage as WebPage;
      started.add(page.index);
      page.document.addCleanup(() {
        cleaned.add(page.index);
        again();
      });
    });
    pages.registry.addLifecycleCallback<Host>(LifecycleEvent.webPageDidLeave, (o, id, info) {
      if (info.timing != LifecycleTiming.afterSuper) return;
      left.add((info.webPage as WebPage).index);
    });
    for (final url in ['a', 'b', 'b', 'c']) {
      pages.pageStarted('https://$url.example/');
    }
    pages.destroy();
    expect(calls, lessThan(100));
    expect(started.toSet().length, started.length, reason: 'indexes $started');
    expect(left..sort(), [...started]..sort());
    expect(cleaned..sort(), [...started]..sort());
  });

  void onLeave(void Function(LifecycleInfo info) body) {
    pages.registry.addLifecycleCallback<Host>(LifecycleEvent.webPageDidLeave, (o, id, info) {
      if (info.timing == LifecycleTiming.afterSuper) body(info);
    });
  }

  test('two leave blocks that each start a page do not recurse', () {
    watchHost();
    pages.pageStarted('https://a.example/');
    var calls = 0;
    void start() {
      if (++calls < 50) pages.pageStarted('https://login.example/');
    }

    onLeave((_) => start());
    onLeave((_) => start());
    final page = pages.pageStarted('https://b.example/')!;
    expect(calls, lessThan(50));
    expect(log, ['webPageDidStart 1', 'webPageDidLeave 1', 'webPageDidStart 2', 'webPageDidLeave 2', 'webPageDidStart 3', 'webPageDidLeave 3', 'webPageDidStart 4']);
    expect(pages.currentPage, same(page));
  });

  test('the page a leave block started is left for a navigation', () {
    pages.pageStarted('https://a.example/');
    final reasons = <WebPageLeaveReason?>[];
    var nested = 0;
    onLeave((info) {
      reasons.add((info.webPage as WebPage).leaveReason);
      if (nested++ == 0) pages.pageStarted('https://b.example/');
    });
    pages.pageStarted('https://b.example/');
    expect(reasons, [WebPageLeaveReason.navigation, WebPageLeaveReason.navigation]);
  });

  test('a leave block that throws keeps the cleanups and does not block later pages', () {
    final cleaned = <int>[];
    pages.pageStarted('https://a.example/')!.document.addCleanup(() => cleaned.add(1));
    var calls = 0;
    onLeave((_) {
      if (++calls == 1) {
        pages.pageStarted('https://login.example/')!.document.addCleanup(() => cleaned.add(2));
      } else if (calls == 2) {
        throw StateError('boom');
      }
    });
    expect(() => pages.pageStarted('https://b.example/'), throwsStateError);
    expect(cleaned, [1, 2]);
    expect(pages.pageStarted('https://c.example/'), isNotNull);
  });

  test('destroy inside the second leave ends it', () {
    final cleaned = <int>[];
    pages.pageStarted('https://a.example/');
    var calls = 0;
    onLeave((_) {
      if (++calls == 1) {
        pages.pageStarted('https://login.example/')!.document.addCleanup(() => cleaned.add(2));
      } else {
        pages.destroy();
      }
    });
    expect(pages.pageStarted('https://b.example/'), isNull);
    expect(calls, 2);
    expect(cleaned, [2]);
  });

  test('a failure for either address of a failed page is the same failure', () {
    pages.pageStarted('http://a.example/');
    expect(pages.pageFailed(url: 'https://a.example/', errorCode: -1), isTrue);
    expect(pages.pageFailed(url: 'http://a.example/', errorCode: -1), isFalse);
    expect(pages.pageFailed(url: 'https://a.example/', errorCode: -1), isFalse);
    expect(pages.currentPage.index, 1);
  });

  test('a host torn down before destroy() still hears the last webPageDidLeave', () {
    watchHost();
    pages.pageStarted('https://a.example/');
    pages.registry.runDealloc();
    pages.destroy();
    expect(log, ['webPageDidStart 1', 'webPageDidLeave 1']);
  });

  test('a failure after the failed page finished is a new page', () {
    watchHost();
    pages.pageStarted('https://a.example/');
    expect(pages.pageFailed(url: 'https://a.example/', errorCode: -1), isTrue);
    expect(pages.pageFinished(), isFalse);
    expect(pages.pageFailed(url: 'https://a.example/', errorCode: -1), isTrue);
    expect(log, ['webPageDidStart 1', 'webPageDidFail 1', 'webPageDidLeave 1', 'webPageDidStart 2', 'webPageDidFail 2']);
  });

  test('without a host the controller is the owner and two controllers stay apart', () {
    final a = WebPageController();
    final b = WebPageController();
    a.registry.addLifecycleCallback<WebPageController>(
        LifecycleEvent.webPageDidStart, (o, id, i) => log.add('a ${identical(o, a)}'));
    b.registry.addLifecycleCallback<WebPageController>(
        LifecycleEvent.webPageDidStart, (o, id, i) => log.add('b ${identical(o, b)}'));
    a.pageStarted('https://a.example/');
    expect(log, ['a true']);
    expect(LifecycleRegistry.of(a), same(a.registry));
    expect(LifecycleRegistry.of(host), same(pages.registry));
  });

  test('the web page events are the last five names of LifecycleEvent', () {
    final names = LifecycleEvent.values.map((e) => e.name).toList();
    expect(names[names.length - 6], 'didTouchOutside');
    expect(WebPageController.events.map((e) => e.name).toList(), names.sublist(names.length - 5));
  });

  test('after a failed page, a failure for another address with no start is a page of its own', () {
    final pages = WebPageController();
    pages.pageStarted('https://a.example/');
    expect(pages.pageFailed(url: 'https://a.example/', errorCode: -2), isTrue);
    expect(pages.pageFailed(url: 'https://a.example/', errorCode: -2), isFalse);
    expect(pages.pageFailed(errorCode: -2), isFalse);
    expect(pages.pageFailed(url: 'https://b.example/', errorCode: -11), isTrue);
    expect(pages.currentPage.index, 2);
    expect(pages.currentPage.url, 'https://b.example/');
    expect(pages.pageStarted('https://b.example/'), same(pages.currentPage));
    expect(pages.currentPage.index, 2);
  });

  // Recorded with webview_flutter 4.14.1 (2026-12-23), a self-signed page: onSslAuthError, then onPageFinished; no
  // onPageStarted and no onWebResourceError. The app forwards the SSL callback to pageFailed with the address it loads.
  test('an SSL error forwarded by the app fails the page and the finish after it is ignored', () {
    final pages = WebPageController();
    pages.pageStarted('https://a.example/');
    pages.pageFinished();
    expect(pages.pageFailed(url: 'https://bad.example/', description: 'SSL'), isTrue);
    expect(pages.pageFinished('https://bad.example/'), isFalse);
    expect(pages.currentPage.index, 2);
    expect(pages.currentPage.isFailed, isTrue);
    expect(pages.currentPage.isFinished, isFalse);
  });
  test('a torn-down target of a page\'s own forward hears nothing', () {
    pages.pageStarted('https://a.example/');
    final owner = Object();
    final other = LifecycleRegistry.of(owner);
    for (final e in WebPageController.events) {
      other.addLifecycleCallback<Object>(e, (o, id, i) => log.add(e.name));
    }
    pages.currentPage.registry.forwardLifecycleEvents(other);
    other.runDealloc();
    pages.pageFinished();
    pages.pageStarted('https://b.example/');
    expect(log, isEmpty);
  });

  void onPageLeave(void Function(int? index) body) {
    pages.registry.addLifecycleCallback<Host>(LifecycleEvent.webPageDidLeave, (o, id, info) {
      if (info.timing == LifecycleTiming.afterSuper) body(_index(info));
    });
  }

  test('a throw from a leave within a leave does not block the next start', () {
    pages.pageStarted('https://a.example/');
    onPageLeave((index) {
      if (index == 1) pages.pageStarted('https://login.example/');
    });
    onPageLeave((index) {
      if (index == 1) pages.pageStarted('https://other.example/');
      if (index == 2) throw StateError('boom');
    });
    expect(() => pages.pageStarted('https://b.example/'), throwsStateError);
    expect(pages.pageStarted('https://c.example/')?.url, 'https://c.example/');
  });

  test('a throw from the leave of a page a leave block started does not block the next start', () {
    pages.pageStarted('https://a.example/');
    onPageLeave((index) {
      if (index == 1) pages.pageStarted('https://login.example/');
      if (index == 2) throw StateError('boom');
    });
    expect(() => pages.pageStarted('https://b.example/'), throwsStateError);
    expect(pages.pageStarted('https://c.example/')?.url, 'https://c.example/');
  });

  test('after a cleanup threw, a page a later leave block starts is not dropped', () {
    pages.pageStarted('https://a.example/')!.document.addCleanup(() => throw StateError('boom'));
    expect(() => pages.pageStarted('https://b.example/'), throwsStateError);
    pages.pageStarted('https://c.example/');
    onPageLeave((index) {
      if (index == 2) pages.pageStarted('https://login.example/');
    });
    expect(pages.pageStarted('https://d.example/')?.index, 4);
  });

  test('limit: the finish of another navigation finishes the loading page', () {
    watchHost();
    final page = pages.pageStarted('https://p.example/')!;
    expect(pages.pageFinished('https://x.example/'), isTrue);
    expect(pages.pageFinished('https://p.example/'), isFalse);
    expect(log, ['webPageDidStart 1', 'webPageDidFinish 1']);
    expect(page.url, 'https://p.example/');
  });

}
