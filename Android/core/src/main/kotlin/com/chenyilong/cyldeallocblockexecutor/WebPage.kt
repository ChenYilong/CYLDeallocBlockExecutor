package com.chenyilong.cyldeallocblockexecutor

/** Why a [WebPage] was left. */
enum class WebPageLeaveReason {
    /** Another page started to load. */
    navigation,

    /** The same address started to load again: a reload, or a link to the address the page already shows. */
    reload,

    /** The web view was destroyed. */
    destroyed,
}

/** Why the main document of a [WebPage] failed to load: the platform's error code and text, and the address that failed. */
data class WebPageError(val code: Int, val description: String? = null, val url: String? = null)

/**
 * A scope of the JavaScript side of a [WebPage]: what is registered on it is released when the scope ends. Every page has the
 * scope [WebPage.document], which ends when the page is left (a navigation, a reload, the destruction of the web view): use it
 * for native state kept for the page's document, such as the listeners a script registered through a bridge. A page can open
 * more scopes by name ([WebPage.scope]) for parts of the document that end earlier (a component a script mounts and unmounts);
 * [WebPage.endScope] ends one, and every scope still open ends with the page, before the document scope.
 *
 * The scope is the owner of its own [registry]: a cleanup is a teardown block of that registry, run once by `runDealloc()`.
 * Not thread-safe: use it on the thread of the web view's callbacks (the main thread).
 */
class WebPageScope internal constructor(
    /** The page the scope belongs to. */
    val page: WebPage,
    /** [WebPage.DOCUMENT] for the document scope, else the name it was opened under. */
    val name: String,
) {
    /** The registry whose owner is this scope; its teardown blocks are the cleanups. */
    val registry: LifecycleRegistry = LifecycleRegistry.of(this)

    /** True once the scope ended; its cleanups have run (or are running). */
    var isEnded = false
        private set

    /** How many cleanups wait for the scope to end; 0 once it ended. */
    val cleanupCount: Int get() = if (isEnded) 0 else registry.blockCount

    /**
     * Registers [cleanup]; it runs once, when the scope ends, in the order the cleanups were added. With a [key] it replaces the
     * cleanup added before under that key. Returns the identifier for [cancelCleanup]. On a scope that already ended there is
     * nothing to wait for: [cleanup] runs at once and 0 is returned.
     */
    @JvmOverloads
    fun addCleanup(key: String? = null, cleanup: () -> Unit): Int {
        if (isEnded) {
            cleanup()
            return 0
        }
        return registry.addDeallocCallback<WebPageScope>(key) { _, _, _ -> cleanup() }
    }

    /** Removes one cleanup by [identifier] or by [key] without running it; true when one was removed. */
    fun cancelCleanup(identifier: Int? = null, key: String? = null): Boolean =
        !isEnded && registry.cancelDeallocCallback(identifier, key)

    internal fun end() {
        if (isEnded) return
        isEnded = true
        registry.runDealloc()
    }
}

/**
 * One page shown in a web view, from the start of its load until the next page starts or the web view is destroyed. It is the
 * owner object of the page: `LifecycleRegistry.of(page)` (also [registry]) takes blocks for the web page events of this page
 * alone and teardown blocks that run once when the page is left. A reload is a new page.
 *
 * Created by [WebPageController] only. The first page of a controller (index 0) is the blank page before the first load: it
 * never starts, and it is left without a `webPageDidLeave` when the first load starts.
 */
class WebPage internal constructor(
    /** 0 for the blank page before the first load, one more for every page that starts. */
    val index: Int,
    url: String?,
    isReload: Boolean,
) {
    companion object {
        /** The name of the scope every page has: [document]. */
        const val DOCUMENT = "document"
    }

    /** The registry whose owner is this page: its own web page events, and teardown blocks that run when it is left. */
    val registry: LifecycleRegistry = LifecycleRegistry.of(this)

    /** The address: the one the load started with, then the one of the last commit or history update (a redirect, a fragment, `pushState`). */
    var url: String? = url
        internal set

    /** True when the page loads the address the page before it showed (a reload or a link to the same address), or when the web view reported a reload. */
    var isReload: Boolean = isReload
        internal set

    /** True from `webPageDidStart` on. False only for the blank page before the first load. */
    var isStarted = false
        internal set

    /** True from `webPageDidCommit` on. */
    var isCommitted = false
        internal set

    /** True from `webPageDidFinish` on. */
    var isFinished = false
        internal set

    /** A failed page got its finish: a later failure, also for the same address, is another load. */
    internal var failureOver = false

    /** Set from `webPageDidFail` on. */
    var error: WebPageError? = null
        internal set

    /** True from `webPageDidFail` on. */
    val isFailed: Boolean get() = error != null

    /** Set when the page is left, before `webPageDidLeave` fires. */
    var leaveReason: WebPageLeaveReason? = null
        internal set

    /** True once the page was left. */
    val isLeft: Boolean get() = leaveReason != null

    /** The scope of the page's document: it ends when the page is left, after the named scopes and before the page's own teardown blocks. */
    val document: WebPageScope = WebPageScope(this, DOCUMENT)

    private val scopes = LinkedHashMap<String, WebPageScope>()

    /** The names of the open scopes other than [document], in the order they were opened. */
    val openScopeNames: List<String> get() = scopes.keys.toList()

    /**
     * The open scope [name], opened on first use; [DOCUMENT] gives [document]. After [endScope] the same name opens a new scope.
     * On a page that was left it gives a scope that has already ended, so a cleanup added to it runs at once.
     */
    fun scope(name: String): WebPageScope {
        if (name == DOCUMENT) return document
        scopes[name]?.let { return it }
        val scope = WebPageScope(this, name)
        if (isLeft) scope.end() else scopes[name] = scope
        return scope
    }

    /**
     * Ends the open scope [name]: its cleanups run once, in the order they were added. True when a scope was open under that
     * name. The document scope cannot be ended by hand (false): it ends when the page is left.
     */
    fun endScope(name: String): Boolean {
        val scope = scopes.remove(name) ?: return false
        scope.end()
        return true
    }

    /** The page is going away: the named scopes in the order they were opened, the document scope, then the page's teardown blocks. */
    internal fun release() {
        while (scopes.isNotEmpty()) {
            val name = scopes.keys.first()
            scopes.remove(name)?.end()
        }
        document.end()
        registry.runDealloc()
    }
}

/**
 * The lifecycle of the pages of one web view: it gives every page that loads its own owner object ([WebPage]), fires the web
 * page events and releases what was registered for a page when the page goes away. It holds no Android type, so it runs on
 * the JVM; `AndroidBinding.observeWebView` in the `binding` folder feeds it from the `WebViewClient` callbacks the app forwards.
 *
 * Events (each fires `beforeSuper` then `afterSuper` back to back, with `info.webPage`):
 * - `webPageDidStart`: [pageStarted]. Every call is a new page, also a second call for a redirect. One exception: a start that comes right after a failure reported without a start, for the same address, is that same load and keeps the page that failure started (nothing fires, it is not a reload);
 * - `webPageDidCommit`: [pageCommitted], once per page;
 * - `webPageDidFinish`: [pageFinished], once per page and never after a failure (a web view reports "finished" for its error page too);
 * - `webPageDidFail`: [pageFailed] for the main document, once per page; a failure of a sub-resource (an image, a frame) is ignored;
 * - `webPageDidLeave`: the page before a new page, and the current page in [destroy]. Right after it the page's scopes end
 *   (named scopes, then [WebPage.document]) and the page's teardown blocks run: once, in identifier order.
 *
 * Where blocks go: on a page (`LifecycleRegistry.of(page)`) for that page alone; on the [host] ([registry]) for every page of
 * this controller, with the host as the block's owner; on `LifecycleCenter` for every web view (the owner is the page; a global
 * observer hears each event once). A same-document change of the address (a fragment, `pushState`) reported through
 * [historyUpdated] does not end the page.
 *
 * Not thread-safe: call it on the thread of the web view's callbacks (the main thread). It relies on the order in which the web
 * view reports its callbacks.
 *
 * @param host the object that also receives every page's events, typically the web view; null: this controller. Held weakly.
 */
class WebPageController @JvmOverloads constructor(host: Any? = null) {
    companion object {
        /** The web page events. A page goes through start, commit and finish, but a web view can report finish before commit (for example for loadDataWithBaseURL); a failed page fires neither commit nor finish. */
        @JvmField
        val events: Set<LifecycleEvent> = linkedSetOf(
            LifecycleEvent.webPageDidStart,
            LifecycleEvent.webPageDidCommit,
            LifecycleEvent.webPageDidFinish,
            LifecycleEvent.webPageDidFail,
            LifecycleEvent.webPageDidLeave,
        )
    }

    /** The registry of the host: blocks added here run for the events of every page of this controller. */
    val registry: LifecycleRegistry = LifecycleRegistry.of(host ?: this)

    /** The page that is shown. Held strongly here: a registry holds its owner weakly. Index 0 is the blank page before the first load. */
    var currentPage: WebPage = newPage(0, null, false)
        private set

    /** The page that a failure reported without a start created: only the very next call, a start for the same address, may adopt it. */
    private var adoptNext: WebPage? = null

    /** True while a page that a leave block started is left: that leave cannot start another one. */
    private var replacing = false

    /** How many leaves are running now: more than one while a block of a leave starts a page. */
    private var leaving = 0

    /** True after [destroy]: no page is shown and every later call is ignored. */
    var isDestroyed = false
        private set

    private fun newPage(index: Int, url: String?, isReload: Boolean): WebPage {
        val page = WebPage(index, url, isReload)
        page.registry.hookInstalled = true
        page.registry.forwardLifecycleEvents(registry, events)
        return page
    }

    private fun fire(page: WebPage, event: LifecycleEvent) {
        val info = LifecycleInfo(webPage = page)
        page.registry.fireAutomatic(event, LifecycleTiming.beforeSuper, info)
        page.registry.fireAutomatic(event, LifecycleTiming.afterSuper, info)
    }

    private fun leave(page: WebPage, reason: WebPageLeaveReason) {
        // A block of the leave may destroy the web view: the page is already being left, so it is not left a second time.
        if (page.isLeft) return
        page.leaveReason = reason
        leaving++
        // The cleanups run also when a block of the leave throws.
        try {
            if (page.isStarted) fire(page, LifecycleEvent.webPageDidLeave)
        } finally {
            try {
                page.release()
            } finally {
                leaving--
            }
        }
    }

    /**
     * A page starts to load at [url] (`WebViewClient.onPageStarted`): the page before it is left (`webPageDidLeave`, its scopes
     * and teardown blocks), then [currentPage] is the new page and `webPageDidStart` fires. The reason of the leave is
     * [WebPageLeaveReason.reload] when [url] is the address the page before it showed, else [WebPageLeaveReason.navigation].
     * Returns the new page, or null after [destroy]. Exception: when the call right before this one was [pageFailed] for a failure that had no start
     * (it started a page of its own) and [url] is that page's address, the load is the same: that page is returned, no page is left or started
     * and nothing fires. Any other call in between (the error page's commit or finish) ends that chance, and the start is a new load.
     * A page that a block or cleanup of the leave starts is left too, before the page that was asked for is made; while that
     * second page is left, a start is ignored.
     */
    fun pageStarted(url: String? = null): WebPage? {
        if (isDestroyed || replacing) return null
        val before = currentPage
        // The start that comes right after a failure reported without a start, for the same address, is that same load: the page the failure
        // started is kept (no second page, no reload). Any other call in between ends the chance (see [adoptNext]).
        val adopt = adoptNext
        adoptNext = null
        if (adopt != null && adopt === before && !before.isLeft && url == before.url) return before
        val isReload = before.isStarted && url != null && url == before.url
        // A second block of a running leave starts a page: the page the first one started is left, and that leave starts none.
        val inLeave = leaving > 0 && !before.isLeft
        if (inLeave) replacing = true
        try {
            leave(before, if (isReload) WebPageLeaveReason.reload else WebPageLeaveReason.navigation)
        } finally {
            if (inLeave) replacing = false
        }
        // A block of the leave may have destroyed the web view.
        if (isDestroyed) return null
        // Or started a page: that one is left too, so that every started page gets its leave and its cleanups.
        val nested = currentPage
        if (nested !== before) {
            replacing = true
            try {
                leave(nested, WebPageLeaveReason.navigation)
            } finally {
                replacing = false
            }
            if (isDestroyed) return null
        }
        val page = newPage(nested.index + 1, url, isReload)
        page.isStarted = true
        currentPage = page
        fire(page, LifecycleEvent.webPageDidStart)
        return page
    }

    /**
     * The document of the current page is committed and its content starts to show (`WebViewClient.onPageCommitVisible`, API 23).
     * Fires `webPageDidCommit` once per page; [url], when given, becomes the page's address. Ignored (false) before the first
     * start, for a page that failed, a second time and after [destroy].
     */
    fun pageCommitted(url: String? = null): Boolean {
        val page = currentPage
        adoptNext = null
        if (isDestroyed || !page.isStarted || page.isCommitted || page.isFailed) return false
        page.isCommitted = true
        if (url != null) page.url = url
        fire(page, LifecycleEvent.webPageDidCommit)
        return true
    }

    /**
     * The current page finished loading (`WebViewClient.onPageFinished`). Fires `webPageDidFinish` once per page. Ignored (false)
     * before the first start, a second time, for a page that failed (the web view reports its error page as finished) and after [destroy].
     */
    @Suppress("UNUSED_PARAMETER", "kotlin:S1172") // [url] mirrors the callback; the page keeps the address of its start, commit or history update.
    fun pageFinished(url: String? = null): Boolean {
        val page = currentPage
        adoptNext = null
        if (page.isFailed) page.failureOver = true
        if (isDestroyed || !page.isStarted || page.isFinished || page.isFailed) return false
        page.isFinished = true
        fire(page, LifecycleEvent.webPageDidFinish)
        return true
    }

    /**
     * A load failed (`WebViewClient.onReceivedError`). Only a failure of the main document ([isMainFrame]) fails the page:
     * `webPageDidFail` fires once, with [WebPage.error]. A failure reported while no load is open (before the first start, or
     * after the current page finished, or after it failed, for another address) belongs to a load whose start was not reported: a new page is started for it first
     * (the page before it is left), then that page fails. Ignored (false) for a sub-resource, for a second report of the same failure (the same address, or none) before that load finished and
     * after [destroy].
     */
    @JvmOverloads
    fun pageFailed(url: String? = null, errorCode: Int = 0, description: String? = null, isMainFrame: Boolean = true): Boolean {
        adoptNext = null
        val shown = currentPage
        // A second report of the same failure. A failure for another address is a load whose start was not reported.
        val repeated = shown.isFailed && !shown.failureOver && (url == null || url == shown.url || url == shown.error?.url)
        if (isDestroyed || !isMainFrame || repeated) return false
        var inferred = false
        if (!shown.isStarted || shown.isFinished || shown.isFailed) { pageStarted(url) ?: return false; inferred = true }
        // A block of the start may have destroyed the web view: the page is already left, so it does not fail.
        if (isDestroyed) return false
        val page = currentPage
        if (inferred) adoptNext = page
        page.error = WebPageError(errorCode, description, url ?: page.url)
        fire(page, LifecycleEvent.webPageDidFail)
        return true
    }

    /**
     * The web view updated its history for the current page (`WebViewClient.doUpdateVisitedHistory`): [url] becomes the page's
     * address and [isReload] true marks the page as a reload. No event fires and the page is not left: this is how a redirect's
     * final address and a same-document change (a fragment, `pushState`) arrive. Ignored before the first start and after [destroy].
     */
    fun historyUpdated(url: String?, isReload: Boolean = false) {
        adoptNext = null
        val page = currentPage
        if (isDestroyed || !page.isStarted) return
        if (isReload) page.isReload = true
        if (url != null) page.url = url
    }

    /**
     * The web view is destroyed: the current page is left with [WebPageLeaveReason.destroyed] (`webPageDidLeave`, its scopes and
     * teardown blocks). Call it before `WebView.destroy()`. A second call does nothing.
     */
    fun destroy() {
        if (isDestroyed) return
        isDestroyed = true
        leave(currentPage, WebPageLeaveReason.destroyed)
    }
}
