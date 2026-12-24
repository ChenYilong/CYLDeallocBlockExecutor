//
//  CYLWebPage.swift
//  CYLDeallocBlockExecutor
//
//  Copyright © 2026 https://github.com/ChenYilong . All rights reserved.
//
//  Status (2026-12-23): unit-tested, and run with real page loads in a WKWebView on iOS 27.2 and 17.5 simulators; not on a device.
//  The iOS port of Android's WebPageController, WebPage and WebViewPageBinding.
//

import Foundation
import WebKit

/**
 * Why a `CYLWebPage` was left.
 */
public enum CYLWebPageLeaveReason {
    /// Another page started to load.
    case navigation
    /// The same address started to load again: a reload, or a link to the address the page already shows.
    case reload
    /// The web view was destroyed.
    case destroyed
}

/**
 * Why the main document of a `CYLWebPage` failed to load: the platform's error code, domain and text, and the address that failed.
 */
public struct CYLWebPageError: Equatable {
    public let code: Int
    public let domain: String?
    public let description: String?
    public let url: URL?

    public init(code: Int, domain: String? = nil, description: String? = nil, url: URL? = nil) {
        self.code = code
        self.domain = domain
        self.description = description
        self.url = url
    }
}

/**
 * A scope of the JavaScript side of a `CYLWebPage`: what is registered on it is released when the scope ends. Every page has
 * the scope `CYLWebPage.document`, which ends when the page is left. A page can open more scopes by name
 * (`CYLWebPage.scope(_:)`) for parts of the document that end earlier; `CYLWebPage.endScope(_:)` ends one, and every scope
 * still open ends with the page, before the document scope.
 *
 * A cleanup is a teardown block of the scope object: it also runs if the scope is deallocated without having ended.
 * Main thread only.
 */
public final class CYLWebPageScope: NSObject {

    /// The page the scope belongs to (nil once the page is gone).
    public private(set) weak var page: CYLWebPage?

    /// `CYLWebPage.documentScopeName` for the document scope, else the name it was opened under.
    public let name: String

    /// True once the scope ended; its cleanups have run (or are running).
    public private(set) var isEnded = false

    init(page: CYLWebPage, name: String) {
        self.page = page
        self.name = name
        super.init()
    }

    /// How many cleanups wait for the scope to end; 0 once it ended.
    public var cleanupCount: Int { isEnded ? 0 : (cylCallbackModel(create: false)?.deallocCallbackCount ?? 0) }

    /**
     * Registers `cleanup`; it runs once, when the scope ends, in the order the cleanups were added. With a `key` it replaces
     * the cleanup added before under that key. On a scope that already ended there is nothing to wait for: `cleanup` runs at
     * once and 0 is returned.
     *
     * Do not capture the object that owns the web view strongly (the view controller as `self`): it holds the web view, the web
     * view holds the page and the page holds this block, a cycle that closing the screen does not break. Capture `[weak self]`,
     * or the object the cleanup releases (a bridge). While the owner is being deallocated a weak `self` is already nil, so
     * work that must happen then needs the object itself.
     *
     * - Returns: The identifier, for `cancelCleanup(identifier:)`.
     */
    @discardableResult
    public func addCleanup(key: String? = nil, _ cleanup: @escaping () -> Void) -> UInt {
        if isEnded {
            cleanup()
            return cylDeallocCallbackIllegalIdentifier
        }
        if let key {
            return cylWillDealloc(key: key) { _, _, _ in cleanup() }
        }
        return cylWillDealloc(callback: { _, _, _ in cleanup() })
    }

    /// Removes one cleanup by identifier without running it; true when one was removed.
    @discardableResult
    public func cancelCleanup(identifier: UInt) -> Bool {
        !isEnded && cylCancelDeallocCallback(identifier: identifier)
    }

    /// Removes one cleanup by key without running it; true when one was removed.
    @discardableResult
    public func cancelCleanup(key: String) -> Bool {
        !isEnded && cylCancelDeallocCallback(key: key)
    }

    func end() {
        if isEnded { return }
        isEnded = true
        cylCallbackModel(create: false)?.runDeallocCallbacksNow()
    }
}

/**
 * One page shown in a web view, from the start of its load until the next page starts or the web view is destroyed. It is the
 * owner object of the page: it takes blocks for the web page events of this page alone (`cylAddLifecycleCallback`) and
 * teardown blocks (`cylWillDealloc`) that run once when the page is left. A reload is a new page.
 *
 * Created by `CYLWebPageController` only. The first page of a controller (index 0) is the blank page before the first load:
 * it never starts, and it is left without a `webPageDidLeave` when the first load starts.
 */
public final class CYLWebPage: NSObject {

    /// The name of the scope every page has: `document`.
    public static let documentScopeName = "document"

    /// 0 for the blank page before the first load, one more for every page that starts.
    public let index: Int

    /// The address: the one the load started with, then the one of the last commit or history update.
    public internal(set) var url: URL?

    /// True when the page loads the address the page before it showed, or when the web view reported a reload.
    public internal(set) var isReload: Bool

    /// True from `webPageDidStart` on. False only for the blank page before the first load.
    public internal(set) var isStarted = false

    /// True from `webPageDidCommit` on.
    public internal(set) var isCommitted = false

    /// True from `webPageDidFinish` on.
    public internal(set) var isFinished = false

    /// Set from `webPageDidFail` on.
    public internal(set) var error: CYLWebPageError?

    /// True from `webPageDidFail` on.
    public var isFailed: Bool { error != nil }

    /// A failed page got its finish: a later failure, also for the same address, is another load.
    var failureOver = false

    /// Set when the page is left, before `webPageDidLeave` fires.
    public internal(set) var leaveReason: CYLWebPageLeaveReason?

    /// True once the page was left.
    public var isLeft: Bool { leaveReason != nil }

    /// The scope of the page's document: it ends when the page is left, after the named scopes and before the page's teardown blocks.
    public private(set) lazy var document = CYLWebPageScope(page: self, name: CYLWebPage.documentScopeName)

    private var scopes: [(name: String, scope: CYLWebPageScope)] = []

    init(index: Int, url: URL?, isReload: Bool) {
        self.index = index
        self.url = url
        self.isReload = isReload
        super.init()
    }

    /// The names of the open scopes other than `document`, in the order they were opened.
    public var openScopeNames: [String] { scopes.map { $0.name } }

    /**
     * The open scope `name`, opened on first use; `documentScopeName` gives `document`. After `endScope(_:)` the same name
     * opens a new scope. On a page that was left it gives a scope that has already ended, so a cleanup added to it runs at once.
     */
    public func scope(_ name: String) -> CYLWebPageScope {
        if name == CYLWebPage.documentScopeName { return document }
        if let open = scopes.first(where: { $0.name == name }) { return open.scope }
        let scope = CYLWebPageScope(page: self, name: name)
        if isLeft {
            scope.end()
        } else {
            scopes.append((name, scope))
        }
        return scope
    }

    /**
     * Ends the open scope `name`: its cleanups run once. True when a scope was open under that name. The document scope
     * cannot be ended by hand (false): it ends when the page is left.
     */
    @discardableResult
    public func endScope(_ name: String) -> Bool {
        guard let index = scopes.firstIndex(where: { $0.name == name }) else { return false }
        scopes.remove(at: index).scope.end()
        return true
    }

    /// The page is going away: the named scopes in the order they were opened, the document scope, then the page's teardown blocks.
    func release() {
        while !scopes.isEmpty {
            scopes.removeFirst().scope.end()
        }
        document.end()
        cylCallbackModel(create: false)?.runDeallocCallbacksNow()
    }
}

/**
 * The lifecycle of the pages of one web view: it gives every page that loads its own owner object (`CYLWebPage`), fires the
 * web page events and releases what was registered for a page when the page goes away. It holds no WebKit type;
 * `CYLWebViewPageBinding` feeds it from the `WKNavigationDelegate` callbacks the app forwards.
 *
 * Events (each fires `.beforeSuper` then `.afterSuper` back to back, with `info.webPage`):
 * - `webPageDidStart`: `pageStarted`. Every call is a new page. One exception: a start that comes right after a failure
 *   reported without a start, for the same address, is that same load and keeps the page that failure started;
 * - `webPageDidCommit`: `pageCommitted`, once per page;
 * - `webPageDidFinish`: `pageFinished`, once per page and never after a failure;
 * - `webPageDidFail`: `pageFailed` for the main document, once per page; a sub-resource failure and a second report of the
 *   same failure are ignored;
 * - `webPageDidLeave`: the page before a new page, and the current page in `destroy()`. Right after it the page's scopes end
 *   and the page's teardown blocks run, once.
 *
 * Where blocks go: on a page for that page alone; on the host for every page of this controller, with the host as the block's
 * owner; on `CYLLifecycleCenter` for every web view (the owner is the page). Main thread only.
 */
public final class CYLWebPageController: NSObject {

    /// The web page events.
    public static let events: Set<CYLLifecycleEvent> = [.webPageDidStart, .webPageDidCommit, .webPageDidFinish,
                                                        .webPageDidFail, .webPageDidLeave]

    private weak var weakHost: NSObject?

    /// The object that also receives every page's events: the host given to `init`, else this controller. Held weakly.
    public var host: NSObject? { weakHost }

    /// The page that is shown. Index 0 is the blank page before the first load.
    public private(set) var currentPage: CYLWebPage

    /// The page that a failure reported without a start created: only the very next call, a start for the same address, may adopt it.
    private var adoptNext: CYLWebPage?

    /// True while a page that a leave block started is left: that leave cannot start another one.
    private var isReplacing = false

    /// How many pages are being left right now (their leave blocks and cleanups run).
    private var runningLeaves = 0

    /// True after `destroy()`: no page is shown and every later call is ignored.
    public private(set) var isDestroyed = false

    /**
     * - Parameter host: the object that also receives every page's events, typically the web view; nil: this controller.
     */
    public init(host: NSObject? = nil) {
        currentPage = CYLWebPage(index: 0, url: nil, isReload: false)
        super.init()
        weakHost = host ?? self
        forward(currentPage)
    }

    private func forward(_ page: CYLWebPage) {
        if let host = weakHost {
            page.cylForwardLifecycleEvents(Self.events, to: host)
        }
    }

    private func fire(_ page: CYLWebPage, _ event: CYLLifecycleEvent) {
        var info = CYLLifecycleInfo()
        info.webPage = page
        page.cylFireLifecycle(event, timing: .beforeSuper, info: info)
        page.cylFireLifecycle(event, timing: .afterSuper, info: info)
    }

    private func leave(_ page: CYLWebPage, _ reason: CYLWebPageLeaveReason) {
        // A block of the leave may destroy the web view: the page is already being left, so it is not left a second time.
        if page.isLeft { return }
        page.leaveReason = reason
        runningLeaves += 1
        defer { runningLeaves -= 1 }
        if page.isStarted { fire(page, .webPageDidLeave) }
        page.release()
    }

    /**
     * A page starts to load at `url`: the page before it is left, then `currentPage` is the new page and `webPageDidStart`
     * fires. Returns the new page, or nil after `destroy()`. When the call right before this one was `pageFailed` for a failure
     * that had no start and `url` is that page's address, the load is the same: that page is returned and nothing fires.
     */
    @discardableResult
    public func pageStarted(url: URL? = nil) -> CYLWebPage? {
        if isDestroyed || isReplacing { return nil }
        let before = currentPage
        let adopt = adoptNext
        adoptNext = nil
        if let adopt, adopt === before, !before.isLeft, url == before.url { return before }
        let isReload = before.isStarted && url != nil && url == before.url
        // A second block of a running leave starts a page over the one a first block started: that leave starts no other one.
        let replacingNested = runningLeaves > 0 && !before.isLeft
        if replacingNested { isReplacing = true }
        leave(before, isReload ? .reload : .navigation)
        if replacingNested { isReplacing = false }
        // A block of the leave may have destroyed the web view.
        if isDestroyed { return nil }
        // Or started a page: that one is left too, so that every started page gets its leave and its cleanups.
        let nested = currentPage
        if nested !== before {
            isReplacing = true
            leave(nested, .navigation)
            isReplacing = false
            if isDestroyed { return nil }
        }
        let page = CYLWebPage(index: nested.index + 1, url: url, isReload: isReload)
        forward(page)
        page.isStarted = true
        currentPage = page
        fire(page, .webPageDidStart)
        return page
    }

    /**
     * The document of the current page is committed. Fires `webPageDidCommit` once per page; `url`, when given, becomes the
     * page's address. False before the first start, for a failed page, a second time and after `destroy()`.
     */
    @discardableResult
    public func pageCommitted(url: URL? = nil) -> Bool {
        let page = currentPage
        adoptNext = nil
        if isDestroyed || !page.isStarted || page.isCommitted || page.isFailed { return false }
        page.isCommitted = true
        if let url { page.url = url }
        fire(page, .webPageDidCommit)
        return true
    }

    /**
     * The current page finished loading. Fires `webPageDidFinish` once per page. False before the first start, a second time,
     * for a failed page and after `destroy()`.
     */
    @discardableResult
    public func pageFinished() -> Bool {
        let page = currentPage
        adoptNext = nil
        if page.isFailed { page.failureOver = true }
        if isDestroyed || !page.isStarted || page.isFinished || page.isFailed { return false }
        page.isFinished = true
        fire(page, .webPageDidFinish)
        return true
    }

    /**
     * A load failed. Only a failure of the main document fails the page: `webPageDidFail` fires once per page, with
     * `CYLWebPage.error`. A failure reported while no load is open (before the first start, or after the current page finished
     * or failed) starts a new page for it first, then that page fails. False for a sub-resource, for a second report of the
     * current page's failure (the same address, or none, before that load finishes) and after `destroy()`.
     */
    @discardableResult
    public func pageFailed(url: URL? = nil, errorCode: Int = 0, domain: String? = nil, description: String? = nil,
                           isMainFrame: Bool = true) -> Bool {
        adoptNext = nil
        let shown = currentPage
        // A second report of the same failure. A failure for another address is a load whose start was not reported.
        let repeated = shown.isFailed && !shown.failureOver && (url == nil || url == shown.url || url == shown.error?.url)
        if isDestroyed || !isMainFrame || repeated { return false }
        var inferred = false
        if !shown.isStarted || shown.isFinished || shown.isFailed {
            if pageStarted(url: url) == nil { return false }
            inferred = true
        }
        // A block of the start may have destroyed the web view: the page is already left, so it does not fail.
        if isDestroyed { return false }
        let page = currentPage
        if inferred { adoptNext = page }
        page.error = CYLWebPageError(code: errorCode, domain: domain, description: description, url: url ?? page.url)
        fire(page, .webPageDidFail)
        return true
    }

    /**
     * The current page's address changed without a new load (a redirect's final address, a fragment, `pushState`), or the web
     * view reported a reload. No event fires and the page is not left. Ignored before the first start and after `destroy()`.
     */
    public func historyUpdated(url: URL?, isReload: Bool = false) {
        adoptNext = nil
        let page = currentPage
        if isDestroyed || !page.isStarted { return }
        if isReload { page.isReload = true }
        if let url { page.url = url }
    }

    /**
     * The web view is destroyed: the current page is left with `.destroyed`. A second call does nothing.
     */
    public func destroy() {
        if isDestroyed { return }
        isDestroyed = true
        leave(currentPage, .destroyed)
    }
}

/**
 * The page lifecycle of one `WKWebView`. It never sets or replaces the web view's `navigationDelegate`: the app's own
 * delegate forwards its callbacks here and keeps doing whatever else it does.
 *
 * - `webView(_:didStartProvisionalNavigation:)`: `didStartProvisionalNavigation(navigation)`;
 * - `webView(_:didCommit:)`: `didCommit(navigation)`;
 * - `webView(_:didFinish:)`: `didFinish(navigation)`;
 * - `webView(_:didFailProvisionalNavigation:withError:)`: `didFailProvisionalNavigation(navigation, withError:)`;
 * - `webView(_:didFail:withError:)`: `didFail(navigation, withError:)`;
 * - a change of the web view's `url` the app observes (`pushState`, a fragment): `historyUpdated(url:isReload:)`.
 *
 * WebKit changes `url` before `didStartProvisionalNavigation`, so the app can forward every change: an address that belongs
 * to a load that then starts is taken back from the page being left, and a page that is not committed takes no address.
 *
 * Cancelled loads (`NSURLErrorCancelled`, and WebKit's "frame load interrupted", 102) are not failures. The current page is
 * left by `onDestroy()`, by the teardown of the `owner` given to `cylObserveWebPages(owner:)`, or when the web view is
 * deallocated (then blocks on the web view itself do not hear that last leave: the web view is already going away). A view
 * controller that owns the web view usually releases it before its own teardown blocks run, so `owner:` alone ends there:
 * call `onDestroy()` in the controller's `deinit` when blocks on the web view must hear the last leave.
 * Get one with `webView.cylObserveWebPages()`. Main thread only.
 */
public final class CYLWebViewPageBinding: NSObject {

    /// The state machine behind the binding.
    public let pages: CYLWebPageController

    private weak var webView: WKWebView?

    /// The page that is shown; index 0 is the blank page before the first load.
    public var currentPage: CYLWebPage { pages.currentPage }

    /// True after `onDestroy()`.
    public var isDestroyed: Bool { pages.isDestroyed }

    /// Numbers the bindings, for the key each one uses on its owner (main thread only).
    private static var lastSerial: UInt = 0

    let serial: UInt

    init(webView: WKWebView) {
        CYLWebViewPageBinding.lastSerial += 1
        serial = CYLWebViewPageBinding.lastSerial
        self.webView = webView
        pages = CYLWebPageController(host: webView)
        super.init()
        historyEntry = { [weak webView] in webView?.backForwardList.currentItem.map { (item: $0, url: $0.url) } }
        isWebViewLoading = { [weak webView] in webView?.isLoading ?? false }
        shownURL = { [weak webView] in webView?.url }
        loadingObservation = webView.observe(\.isLoading) { [weak self] webView, _ in
            if !webView.isLoading { self?.loadingEnded() }
        }
    }

    /// The web view's current history entry and its address. Replaced by the tests, which load no page.
    var historyEntry: () -> (item: AnyObject, url: URL)? = { nil }

    /// The address the web view shows. Replaced by the tests.
    var shownURL: () -> URL? = { nil }

    /// Whether the web view is loading. Replaced by the tests.
    var isWebViewLoading: () -> Bool = { false }

    private var loadingObservation: NSKeyValueObservation?

    /// An address the web view showed that the history did not show as this page's: that of a load about to start, or of a
    /// `goBack()` inside one document. The page takes it only once it is settled; nil when nothing waits.
    private var pendingURL: URL?

    /// The history entry that was current when `pendingURL` started to wait.
    private var pendingItem: AnyObject?

    /// The page was still loading when `pendingURL` started to wait, so it can be a `goBack()` inside that page. After a
    /// finished load it is the address of the next one.
    private var pendingIsStep = false

    /// The load of the current page is over (finished, failed, or nothing is loading): an address that changes while the web
    /// view is loading again belongs to the next load, also when the history already shows it (`history.back()`, an address
    /// whose entry `loadHTMLString` left in place).
    private var loadOver = false

    /// The history entry that was current when the page started to load, and its address then.
    private var startEntry: (item: AnyObject, url: URL)?

    /// Nothing is loading, so an address still pending was not the one of a new load: it is the page's.
    func loadingEnded() {
        loadOver = true
        applyPending()
    }

    private func dropPending() {
        pendingURL = nil
        pendingItem = nil
        pendingIsStep = false
    }

    private func applyPending() {
        if let pendingURL { pages.historyUpdated(url: pendingURL) }
        dropPending()
    }

    private func withoutFragment(_ url: URL?) -> String? {
        url.map { String($0.absoluteString.prefix { $0 != "#" }) }
    }

    /// `goBack()` inside one document changes `url` before the history entry moves. The pending address was that step when
    /// another entry now has it and it differs from the page's only in the fragment.
    private func settleFragmentStep() {
        guard pendingIsStep, let pending = pendingURL, let entry = historyEntry(), entry.url == pending, entry.item !== pendingItem,
              withoutFragment(pending) == withoutFragment(currentPage.url) else { return }
        applyPending()
    }

    /// The navigation of the current page.
    private var navigation: WKNavigation?

    /// Navigations another one replaced: their late callbacks are not about the current page.
    private let superseded = NSHashTable<WKNavigation>.weakObjects()

    private func isSuperseded(_ navigation: WKNavigation?) -> Bool {
        navigation.map { superseded.contains($0) } ?? false
    }

    /// Forward `didStartProvisionalNavigation`. `url` defaults to the web view's address.
    public func didStartProvisionalNavigation(_ navigation: WKNavigation?, url: URL? = nil) {
        if isSuperseded(navigation) { return }
        if let previous = self.navigation, previous !== navigation { superseded.add(previous) }
        self.navigation = navigation
        let url = url ?? shownURL()
        loadOver = false
        settleFragmentStep()
        startEntry = historyEntry()
        // The app forwarded this load's address before its start: the page being left keeps its own.
        if pendingURL == url { dropPending() } else { applyPending() }
        pages.pageStarted(url: url)
    }

    /// Forward `didCommit`.
    public func didCommit(_ navigation: WKNavigation?, url: URL? = nil) {
        if isSuperseded(navigation) { return }
        if currentPage.isCommitted { applyPending() } else { dropPending() }
        pages.pageCommitted(url: url ?? committedURL())
    }

    /// The address a commit brought. The web view can already show the address of the next load, asked for while this commit
    /// was on its way; then the history entry has this page's address (a new entry, or the same one redirected), and without
    /// one (nil) the page keeps its own.
    private func committedURL() -> URL? {
        let shown = shownURL()
        let entry = historyEntry()
        if shown == currentPage.url || shown == entry?.url { return shown }
        guard let entry else { return nil }
        return entry.item === startEntry?.item && entry.url == startEntry?.url ? nil : entry.url
    }

    /// Forward `didFinish`.
    public func didFinish(_ navigation: WKNavigation?) {
        if isSuperseded(navigation) { return }
        endLoad()
        pages.pageFinished()
    }

    /// Forward `didFailProvisionalNavigation`. True when the page failed. While the current page is committed and still loading,
    /// the failure is another load's (one that never started, such as a blocked one): the page keeps loading and it is false.
    @discardableResult
    public func didFailProvisionalNavigation(_ navigation: WKNavigation?, withError error: Error) -> Bool {
        !isSuperseded(navigation) && fail(error, provisional: true)
    }

    /// Forward `didFail` (after the commit). True when the page failed.
    @discardableResult
    public func didFail(_ navigation: WKNavigation?, withError error: Error) -> Bool {
        !isSuperseded(navigation) && fail(error)
    }

    /// The load finished or failed (cancelled ones included): a step back the history already shows is settled, one still
    /// waiting is dropped, since this load does not settle it.
    private func endLoad() {
        loadOver = true
        settleFragmentStep()
        pendingIsStep = false
    }

    private func fail(_ error: Error, provisional: Bool = false) -> Bool {
        let error = error as NSError
        let isCancellation = (error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled)
            || (error.domain == "WebKitErrorDomain" && error.code == 102)
        // A provisional failure is never about a committed document: the page's own load goes on.
        if provisional && !isCancellation && currentPage.isCommitted && !currentPage.isFinished && !currentPage.isFailed && !loadOver {
            // Only the address of the load that failed: a pending one of the page (a `goBack()` inside it) still waits.
            if pendingURL == (error.userInfo[NSURLErrorFailingURLErrorKey] as? URL) { dropPending() }
            return false
        }
        endLoad()
        if isCancellation { return false }
        // A pending address is that of the load that failed: the page being left does not take it.
        dropPending()
        return pages.pageFailed(url: error.userInfo[NSURLErrorFailingURLErrorKey] as? URL, errorCode: error.code,
                                domain: error.domain, description: error.localizedDescription)
    }

    /// The web view's address changed: a committed page follows it and is not left. Ignored while the page is not committed,
    /// where the change is a redirect (`didCommit` brings the address) or WebKit going back to the old document's address.
    public func historyUpdated(url: URL?, isReload: Bool = false) {
        let page = currentPage
        var newURL: URL?
        if let url, page.isCommitted {
            settleFragmentStep()
            // A fragment the page's own load adds is the page's.
            let ownFragment = !loadOver && url.fragment != nil && withoutFragment(url) == withoutFragment(page.url)
            // While loading: an address after this page's load is over, or one the history does not show, is the next load's
            // (or that of a `goBack()` inside one document, settled when the loading ends).
            if isWebViewLoading() && !ownFragment && (loadOver || historyEntry()?.url != url) {
                if url == page.url {
                    dropPending()
                } else {
                    pendingURL = url
                    pendingItem = historyEntry()?.item
                    pendingIsStep = !loadOver
                }
            } else {
                dropPending()
                newURL = url
            }
        }
        pages.historyUpdated(url: newURL, isReload: isReload)
    }

    /// The blocks of the owner whose teardown also destroys the binding. The owner itself is not held, not even weakly:
    /// a weak reference to an object that is being deallocated aborts, and an owner can ask for its binding in its `deinit`.
    private weak var ownerModel: CYLCallbackModel?
    private var hadOwner = false
    private var ownerGeneration: UInt = 0

    /// The owner is gone, or going, and its block has not run yet (it waits for the main queue).
    var isOwnerGone: Bool { hadOwner && (ownerModel?.isTornDown ?? true) }

    private var ownerKey: String { "cyl.webview.\(serial)" }

    private func cancelOwnerBlock() {
        guard let model = ownerModel, let identifier = model.deallocIdentifier(key: ownerKey) else { return }
        _ = model.removeDeallocCallback(identifier: identifier)
    }

    /// One owner at a time: the block on the owner before is cancelled.
    func setOwner(_ newOwner: NSObject) {
        ownerGeneration += 1
        let generation = ownerGeneration
        // The owner holds the binding weakly: a long-lived owner keeps no destroyed binding, and no page.
        newOwner.cylWillDealloc(key: ownerKey) { [weak self] _, _, _ in
            guard let binding = self else { return }
            // A later owner may have taken over while this waited for the main queue.
            let end = { if binding.ownerGeneration == generation { binding.onDestroy() } }
            if Thread.isMainThread {
                end()
            } else {
                DispatchQueue.main.async(execute: end)
            }
        }
        let model = newOwner.cylCallbackModel(create: true)
        if ownerModel !== model { cancelOwnerBlock() }
        ownerModel = model
        hadOwner = true
    }

    /// The current page is left and its blocks run. A second call does nothing.
    public func onDestroy() {
        cancelOwnerBlock()
        ownerModel = nil
        hadOwner = false
        pages.destroy()
    }
}

private var webPageBindingKey: UInt8 = 0

extension WKWebView {

    /**
     * The page lifecycle of this web view, created on first use (one per web view, a new one after `onDestroy()`: forward the
     * delegate callbacks to the binding this call returns). Nothing is installed on the navigation
     * delegate: forward its callbacks to the returned binding.
     *
     * - Parameter owner: with an owner (the view controller that shows the web view, or any object), the binding's
     *   `onDestroy()` also runs with the owner's teardown, on the main thread. A later call with another owner replaces it; a
     *   call without owner keeps it. Such a call can still return the old binding, which ends with the old owner, inside
     *   that owner's `deinit`, and, for an owner whose deallocation moves to the main thread (a view controller, a view, a
     *   class with `isolated deinit`), after it was released off the main thread until the main queue ran: pass the next
     *   owner there.
     *
     * Do not call this in the web view's own `deinit`: when `onDestroy()` or the owner's teardown already destroyed the
     * binding, the call creates one for a web view that is being deallocated, and the app aborts. The same happens in a
     * `cylWillDealloc` block on the web view, even while the binding is alive.
     */
    @discardableResult
    public func cylObserveWebPages(owner: NSObject? = nil) -> CYLWebViewPageBinding {
        // A binding whose owner is gone ends now, not under the next owner.
        if let previous = objc_getAssociatedObject(self, &webPageBindingKey) as? CYLWebViewPageBinding, previous.isOwnerGone {
            previous.onDestroy()
        }
        let existing = objc_getAssociatedObject(self, &webPageBindingKey) as? CYLWebViewPageBinding
        let binding: CYLWebViewPageBinding
        if let existing, !existing.isDestroyed {
            binding = existing
        } else {
            binding = CYLWebViewPageBinding(webView: self)
            // The old binding outlives the replacement of its block: its pages are released outside the callback lock,
            // where a `deinit` among them may call back into this web view.
            withExtendedLifetime(existing) {
                objc_setAssociatedObject(self, &webPageBindingKey, binding, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
                // The block holds the binding, and the binding holds the web view weakly: no cycle.
                cylWillDealloc(key: "cyl.webview.self") { _, _, _ in binding.onDestroy() }
            }
        }
        if let owner { binding.setOwner(owner) }
        return binding
    }
}
