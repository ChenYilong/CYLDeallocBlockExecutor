// The lifecycle of the pages shown in one web view (a port of the Android `WebPageController`, `WebPage` and `WebPageScope`).
// It holds no Flutter widget and no web view package: the callbacks of the app's web view (`webview_flutter`'s
// `NavigationDelegate.onPageStarted`, `onPageFinished`, `onWebResourceError`, `onUrlChange`) call the methods of the controller,
// so no dependency on a web view package is added.
import 'lifecycle_event.dart';
import 'lifecycle_registry.dart';

/// Why a [WebPage] was left.
enum WebPageLeaveReason {
  /// Another page started to load.
  navigation,

  /// The same address started to load again: a reload, or a link to the address the page already shows.
  reload,

  /// The web view was destroyed (the widget's `dispose`).
  destroyed,
}

/// Why the main document of a page failed to load: the platform's error code and text, and the address that failed.
class WebPageError {
  const WebPageError(this.code, [this.description, this.url]);

  final int code;
  final String? description;
  final String? url;

  @override
  bool operator ==(Object other) =>
      other is WebPageError &&
      other.code == code &&
      other.description == description &&
      other.url == url;

  @override
  int get hashCode => Object.hash(code, description, url);

  @override
  String toString() => 'WebPageError($code, $description, $url)';
}

/// The name of the scope every page has: [WebPage.document].
const String webPageDocumentScope = 'document';

/// A scope of the JavaScript side of a [WebPage]: what is registered on it is released when the scope ends. Every page has the
/// scope [WebPage.document], which ends when the page is left. A page can open more scopes by name ([WebPage.scope]) for parts of
/// the document that end earlier; [WebPage.endScope] ends one, and every scope still open ends with the page, before the
/// document scope. The scope is the owner of its own [registry]: a cleanup is a teardown block of that registry.
class WebPageScope {
  WebPageScope._(this.page, this.name) {
    registry = LifecycleRegistry.of(this);
  }

  /// The page the scope belongs to.
  final WebPage page;

  /// [webPageDocumentScope] for the document scope, else the name it was opened under.
  final String name;

  /// The registry whose owner is this scope; its teardown blocks are the cleanups.
  late final LifecycleRegistry registry;

  bool _ended = false;

  /// True once the scope ended; its cleanups have run (or are running).
  bool get isEnded => _ended;

  /// How many cleanups wait for the scope to end; 0 once it ended.
  int get cleanupCount => _ended ? 0 : registry.blockCount;

  /// Registers [cleanup]; it runs once, when the scope ends, in the order the cleanups were added. With a [key] it replaces the
  /// cleanup added before under that key. Returns the identifier for [cancelCleanup]. On a scope that already ended there is
  /// nothing to wait for: [cleanup] runs at once and 0 is returned.
  int addCleanup(void Function() cleanup, {String? key}) {
    if (_ended) {
      cleanup();
      return 0;
    }
    return registry.addDeallocCallback<WebPageScope>((owner, identifier, info) => cleanup(), key: key);
  }

  /// Removes one cleanup by [identifier] or by [key] without running it; true when one was removed.
  bool cancelCleanup({int? identifier, String? key}) =>
      !_ended && registry.cancelDeallocCallback(identifier: identifier, key: key);

  void _end() {
    if (_ended) return;
    _ended = true;
    registry.runDealloc();
  }
}

/// One page shown in a web view, from the start of its load until the next page starts or the web view is destroyed. It is the
/// owner object of the page: `LifecycleRegistry.of(page)` (also [registry]) takes blocks for the web page events of this page
/// alone and teardown blocks that run once when the page is left. A reload is a new page. Created by [WebPageController] only.
/// The first page (index 0) is the blank page before the first load: it never starts, and it is left without a
/// `webPageDidLeave` when the first load starts.
class WebPage {
  WebPage._(this.index, this.url, this.isReload) {
    registry = LifecycleRegistry.of(this);
    document = WebPageScope._(this, webPageDocumentScope);
  }

  /// 0 for the blank page before the first load, one more for every page that starts.
  final int index;

  /// The address: the one the load started with, then the one of the last commit or history update.
  String? url;

  /// True when the page loads the address the page before it showed, or when the web view reported a reload.
  bool isReload;

  /// True from `webPageDidStart` on. False only for the blank page before the first load.
  bool isStarted = false;

  /// True from `webPageDidCommit` on.
  bool isCommitted = false;

  /// True from `webPageDidFinish` on.
  bool isFinished = false;

  /// Set from `webPageDidFail` on.
  WebPageError? error;

  /// A failed page got its finish: a later failure, also for the same address, is another load.
  bool _failureOver = false;

  /// Set when the page is left, before `webPageDidLeave` fires.
  WebPageLeaveReason? leaveReason;

  /// The registry whose owner is this page: its own web page events, and teardown blocks that run when it is left.
  late final LifecycleRegistry registry;

  /// The scope of the page's document: it ends when the page is left, after the named scopes and before the page's teardown blocks.
  late final WebPageScope document;

  final Map<String, WebPageScope> _scopes = {};

  /// True from `webPageDidFail` on.
  bool get isFailed => error != null;

  /// True once the page was left.
  bool get isLeft => leaveReason != null;

  /// The names of the open scopes other than [document], in the order they were opened.
  List<String> get openScopeNames => _scopes.keys.toList();

  /// The open scope [name], opened on first use; [webPageDocumentScope] gives [document]. After [endScope] the same name opens a
  /// new scope. On a page that was left it gives a scope that has already ended, so a cleanup added to it runs at once.
  WebPageScope scope(String name) {
    if (name == webPageDocumentScope) return document;
    final open = _scopes[name];
    if (open != null) return open;
    final scope = WebPageScope._(this, name);
    if (isLeft) {
      scope._end();
    } else {
      _scopes[name] = scope;
    }
    return scope;
  }

  /// Ends the open scope [name]: its cleanups run once, in the order they were added. False for the document scope (it ends
  /// with the page) and an unknown name.
  bool endScope(String name) {
    final scope = _scopes.remove(name);
    if (scope == null) return false;
    scope._end();
    return true;
  }

  /// The page is going away: the named scopes in the order they were opened, the document scope, then the page's teardown blocks.
  void _release() {
    while (_scopes.isNotEmpty) {
      _scopes.remove(_scopes.keys.first)?._end();
    }
    document._end();
    registry.runDealloc();
  }
}

/// The lifecycle of the pages of one web view: it gives every page that loads its own owner object ([WebPage]), fires the web
/// page events and releases what was registered for a page when the page goes away.
///
/// Events (each fires `beforeSuper` then `afterSuper` back to back, with `info.webPage`):
/// - `webPageDidStart`: [pageStarted]. Every call is a new page, also a second call for a redirect;
/// - `webPageDidCommit`: [pageCommitted], once per page. Flutter web view packages have no commit signal: the event fires only
///   when the app calls it;
/// - `webPageDidFinish`: [pageFinished], once per page and never after a failure;
/// - `webPageDidFail`: [pageFailed] for the main document, once per page; a failure of a sub-resource is ignored;
/// - `webPageDidLeave`: the page before a new page, and the current page in [destroy]. Right after it the page's scopes end and
///   the page's teardown blocks run, once.
///
/// Where blocks go: on a page for that page alone; on the host ([registry]) for every page of this controller; on
/// `LifecycleCenter` for every web view. A same-document change of the address reported through [historyUpdated] does not end
/// the page. It relies on the order in which the web view reports its callbacks.
class WebPageController {
  /// [host]: the object that also receives every page's events, typically the widget's state; null: this controller.
  WebPageController({Object? host}) {
    registry = LifecycleRegistry.of(host ?? this);
    currentPage = _newPage(0, null, false);
  }

  /// The web page events, in the order a page goes through them.
  static const Set<LifecycleEvent> events = {
    LifecycleEvent.webPageDidStart,
    LifecycleEvent.webPageDidCommit,
    LifecycleEvent.webPageDidFinish,
    LifecycleEvent.webPageDidFail,
    LifecycleEvent.webPageDidLeave,
  };

  /// The registry of the host: blocks added here run for the events of every page of this controller.
  late final LifecycleRegistry registry;

  /// The page that is shown, held strongly here (a registry holds its owner weakly). Index 0 is the blank page before the first load.
  late WebPage currentPage;

  /// The page that a failure reported without a start created: only the very next call, a start for the same address, may adopt it.
  WebPage? _adoptNext;

  /// True while a page that a leave block started is left: that leave cannot start another one.
  bool _replacing = false;
  /// How many leaves are running now: more than one while a block of a leave starts a page.
  int _leaving = 0;
  bool _destroyed = false;

  /// True after [destroy]: no page is shown and every later call is ignored.
  bool get isDestroyed => _destroyed;

  WebPage _newPage(int index, String? url, bool isReload) {
    final page = WebPage._(index, url, isReload);
    page.registry.hookInstalled = true;
    page.registry.forwardLifecycleEvents(registry, events: events);
    return page;
  }

  void _fire(WebPage page, LifecycleEvent event) {
    for (final timing in const [LifecycleTiming.beforeSuper, LifecycleTiming.afterSuper]) {
      page.registry.fireAutomatic(
          event, timing, LifecycleInfo(event: event, timing: timing, webPage: page));
    }
  }

  void _leave(WebPage page, WebPageLeaveReason reason) {
    // A block of the leave may destroy the web view: the page is already being left, so it is not left a second time.
    if (page.isLeft) return;
    page.leaveReason = reason;
    _leaving++;
    // The cleanups run also when a block of the leave throws.
    try {
      if (page.isStarted) _fire(page, LifecycleEvent.webPageDidLeave);
    } finally {
      try {
        page._release();
      } finally {
        _leaving--;
      }
    }
  }

  /// A page starts to load at [url]: the page before it is left (`webPageDidLeave`, its scopes and teardown blocks), then
  /// [currentPage] is the new page and `webPageDidStart` fires. The reason of the leave is [WebPageLeaveReason.reload] when [url]
  /// is the address the page before it showed, else [WebPageLeaveReason.navigation]. Returns the new page, or null after
  /// [destroy]. Exception: when the call right before this one was [pageFailed] for a failure that had no start (it started a
  /// page of its own) and [url] is that page's address, the load is the same: that page is returned, no page is left or started
  /// and nothing fires. Any other call in between (the error page's commit or finish) ends that chance, and the start is a new load.
  /// A page that a block or cleanup of the leave starts is left too, before the page that was asked for is made; while that
  /// second page is left, a start is ignored.
  WebPage? pageStarted([String? url]) {
    if (_destroyed || _replacing) return null;
    final before = currentPage;
    final adopt = _adoptNext;
    _adoptNext = null;
    if (adopt != null && identical(adopt, before) && !before.isLeft && url == before.url) {
      return before;
    }
    final isReload = before.isStarted && url != null && url == before.url;
    // A second block of a running leave starts a page: the page the first one started is left, and that leave starts none.
    final inLeave = _leaving > 0 && !before.isLeft;
    if (inLeave) _replacing = true;
    try {
      _leave(before, isReload ? WebPageLeaveReason.reload : WebPageLeaveReason.navigation);
    } finally {
      if (inLeave) _replacing = false;
    }
    // A block of the leave may have destroyed the web view.
    if (_destroyed) return null;
    // Or started a page: that one is left too, so that every started page gets its leave and its cleanups.
    final nested = currentPage;
    if (!identical(nested, before)) {
      _replacing = true;
      try {
        _leave(nested, WebPageLeaveReason.navigation);
      } finally {
        _replacing = false;
      }
      if (_destroyed) return null;
    }
    final page = _newPage(nested.index + 1, url, isReload);
    page.isStarted = true;
    currentPage = page;
    _fire(page, LifecycleEvent.webPageDidStart);
    return page;
  }

  /// The document of the current page is committed. Once per page; [url], when given, becomes the page's address. False before
  /// the first start, for a page that failed, a second time and after [destroy].
  bool pageCommitted([String? url]) {
    final page = currentPage;
    _adoptNext = null;
    if (_destroyed || !page.isStarted || page.isCommitted || page.isFailed) return false;
    page.isCommitted = true;
    if (url != null) page.url = url;
    _fire(page, LifecycleEvent.webPageDidCommit);
    return true;
  }

  /// The current page finished loading. Once per page. False before the first start, a second time, for a page that failed
  /// (the web view reports its error page as finished) and after [destroy].
  bool pageFinished([String? url]) {
    final page = currentPage;
    _adoptNext = null;
    if (page.isFailed) page._failureOver = true;
    if (_destroyed || !page.isStarted || page.isFinished || page.isFailed) return false;
    page.isFinished = true;
    _fire(page, LifecycleEvent.webPageDidFinish);
    return true;
  }

  /// A load failed. Only a failure of the main document ([isMainFrame]) fails the page: `webPageDidFail` fires once, with
  /// [WebPage.error]. A failure reported while no load is open (before the first start, or after the current page finished, or after it failed, for another address)
  /// belongs to a load whose start was not reported: a new page is started for it first, then that page fails. False for a
  /// sub-resource, for a second report of the same failure (the same address, or none) before that load finished and after [destroy].
  bool pageFailed({String? url, int errorCode = 0, String? description, bool isMainFrame = true}) {
    _adoptNext = null;
    final shown = currentPage;
    // A second report of the same failure. A failure for another address is a load whose start was not reported.
    final repeated = shown.isFailed && !shown._failureOver && (url == null || url == shown.url || url == shown.error?.url);
    if (_destroyed || !isMainFrame || repeated) return false;
    var inferred = false;
    if (!shown.isStarted || shown.isFinished || shown.isFailed) {
      if (pageStarted(url) == null) return false;
      inferred = true;
    }
    // A block of the start may have destroyed the web view: the page is already left, so it does not fail.
    if (_destroyed) return false;
    final page = currentPage;
    if (inferred) _adoptNext = page;
    page.error = WebPageError(errorCode, description, url ?? page.url);
    _fire(page, LifecycleEvent.webPageDidFail);
    return true;
  }

  /// The web view updated its history for the current page: [url] becomes the page's address and [isReload] true marks it as a
  /// reload. No event fires and the page is not left. Ignored before the first start and after [destroy].
  void historyUpdated(String? url, {bool isReload = false}) {
    final page = currentPage;
    _adoptNext = null;
    if (_destroyed || !page.isStarted) return;
    if (isReload) page.isReload = true;
    if (url != null) page.url = url;
  }

  /// The web view is destroyed (the widget's `dispose`): the current page is left with [WebPageLeaveReason.destroyed]. A second
  /// call does nothing.
  void destroy() {
    if (_destroyed) return;
    _destroyed = true;
    _leave(currentPage, WebPageLeaveReason.destroyed);
  }
}
