package com.chenyilong.cyldeallocblockexecutor

import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

class WebPageControllerTest {
    private val host = Any()
    private val pages = WebPageController(host)
    private val log = mutableListOf<String>()

    @BeforeTest fun reset() = LifecycleCenter.reset()
    @AfterTest fun clean() = LifecycleCenter.reset()

    /** Logs every web page event the host hears as "<event> <page index>". */
    private fun watchHost() {
        for (e in WebPageController.events) {
            pages.registry.addLifecycleCallback<Any>(e) { owner, _, info ->
                assertSame(host, owner)
                log.add("${e.name} ${info.webPage?.index}")
            }
        }
    }

    /** Adds one cleanup to a named scope, one to the document scope and one teardown block to the page; each logs [tag]. */
    private fun register(page: WebPage, tag: String) {
        page.scope("widget").addCleanup { log.add("$tag scope") }
        page.document.addCleanup { log.add("$tag document") }
        page.registry.addDeallocCallback<WebPage> { owner, _, info -> log.add("$tag page ${owner === page} ${info.isDealloc}") }
    }

    @Test fun aLoadedPageFiresStartCommitFinishInOrderWithThePage() {
        watchHost()
        val page = pages.pageStarted("https://a.example/")!!
        assertTrue(pages.pageCommitted("https://a.example/"))
        assertTrue(pages.pageFinished("https://a.example/"))
        assertEquals(listOf("webPageDidStart 1", "webPageDidCommit 1", "webPageDidFinish 1"), log)
        assertSame(page, pages.currentPage)
        assertEquals("https://a.example/", page.url)
        assertTrue(page.isStarted && page.isCommitted && page.isFinished && !page.isFailed && !page.isLeft && !page.isReload)
    }

    @Test fun eachEventFiresBeforeSuperThenAfterSuperOnThePageThenTheHostThenTheGlobalObserversOnce() {
        pages.registry.addLifecycleCallback<Any>(LifecycleEvent.webPageDidStart, LifecycleTiming.beforeSuper) { _, _, i -> log.add("host ${i.timing} ${i.event}") }
        pages.registry.addLifecycleCallback<Any>(LifecycleEvent.webPageDidStart) { _, _, i -> log.add("host ${i.timing}") }
        pages.registry.addLifecycleCallback<Any>(LifecycleEvent.webPageDidFinish) { _, _, _ -> log.add("host finish") }
        LifecycleCenter.addCallback<Any>(LifecycleEvent.webPageDidStart) { owner, _, i -> log.add("global ${owner === i.webPage}") }
        LifecycleCenter.addCallback<WebPage>(LifecycleEvent.webPageDidFinish, ownerType = WebPage::class) { owner, _, _ -> log.add("global finish ${owner.index}") }
        val page = pages.pageStarted("https://a.example/")!!
        // A block on the page itself hears only this page; it runs before the host's block.
        page.registry.addLifecycleCallback<WebPage>(LifecycleEvent.webPageDidFinish) { owner, _, i -> log.add("page finish ${owner === page} ${i.webPage === page}") }
        pages.pageFinished()
        pages.pageStarted("https://b.example/")
        pages.pageFinished()
        assertEquals(
            listOf(
                "host beforeSuper webPageDidStart", "host afterSuper", "global true",
                "page finish true true", "host finish", "global finish 1",
                "host beforeSuper webPageDidStart", "host afterSuper", "global true",
                "host finish", "global finish 2",
            ),
            log,
        )
    }

    @Test fun aNavigationLeavesThePageRunsItsBlocksOnceThenStartsTheNext() {
        watchHost()
        val first = pages.pageStarted("https://a.example/")!!
        pages.pageFinished()
        register(first, "a")
        val second = pages.pageStarted("https://b.example/")!!
        assertEquals(
            listOf("webPageDidStart 1", "webPageDidFinish 1", "webPageDidLeave 1", "a scope", "a document", "a page true true", "webPageDidStart 2"),
            log,
        )
        assertEquals(WebPageLeaveReason.navigation, first.leaveReason)
        assertTrue(first.isLeft && first.document.isEnded)
        assertFalse(second.isReload)
        assertEquals(2, second.index)
        // The next navigation and the destruction do not run the first page's blocks again.
        log.clear()
        pages.pageStarted("https://c.example/")
        pages.destroy()
        assertEquals(listOf("webPageDidLeave 2", "webPageDidStart 3", "webPageDidLeave 3"), log)
    }

    @Test fun aReloadIsANewPageAndRunsThePageBlocksOnce() {
        watchHost()
        val first = pages.pageStarted("https://a.example/")!!
        pages.pageFinished()
        register(first, "a")
        val second = pages.pageStarted("https://a.example/")!!
        assertEquals(WebPageLeaveReason.reload, first.leaveReason)
        assertTrue(second.isReload)
        assertTrue(second !== first)
        register(second, "b")
        pages.pageFinished()
        pages.pageStarted("https://a.example/")
        assertEquals(
            listOf(
                "webPageDidStart 1", "webPageDidFinish 1",
                "webPageDidLeave 1", "a scope", "a document", "a page true true",
                "webPageDidStart 2", "webPageDidFinish 2",
                "webPageDidLeave 2", "b scope", "b document", "b page true true",
                "webPageDidStart 3",
            ),
            log,
        )
    }

    @Test fun destroyLeavesThePageRunsItsBlocksOnceAndIgnoresEveryLaterCall() {
        watchHost()
        val page = pages.pageStarted("https://a.example/")!!
        register(page, "a")
        pages.destroy()
        pages.destroy()
        assertEquals(listOf("webPageDidStart 1", "webPageDidLeave 1", "a scope", "a document", "a page true true"), log)
        assertEquals(WebPageLeaveReason.destroyed, page.leaveReason)
        assertTrue(pages.isDestroyed)
        log.clear()
        assertNull(pages.pageStarted("https://b.example/"))
        assertFalse(pages.pageCommitted())
        assertFalse(pages.pageFinished())
        assertFalse(pages.pageFailed("https://b.example/", -2, "x"))
        pages.historyUpdated("https://b.example/", true)
        assertEquals(emptyList(), log)
        assertSame(page, pages.currentPage)
        assertEquals("https://a.example/", page.url)
        // Nothing waits any more: a cleanup added now runs at once.
        assertEquals(0, page.document.addCleanup { log.add("late") })
        assertEquals(0, page.scope("widget").addCleanup { log.add("late scope") })
        assertEquals(listOf("late", "late scope"), log)
        assertEquals(0, page.document.cleanupCount)
    }

    @Test fun theBlankPageBeforeTheFirstLoadTakesCleanupsAndIsLeftWithoutAnEvent() {
        watchHost()
        val blank = pages.currentPage
        assertEquals(0, blank.index)
        assertFalse(blank.isStarted)
        assertFalse(pages.pageCommitted())
        assertFalse(pages.pageFinished())
        pages.historyUpdated("https://x.example/")
        assertNull(blank.url)
        blank.document.addCleanup { log.add("blank document") }
        assertEquals(1, blank.document.cleanupCount)
        pages.pageStarted("https://a.example/")
        assertEquals(listOf("blank document", "webPageDidStart 1"), log)
        assertEquals(WebPageLeaveReason.navigation, blank.leaveReason)
        // Destroyed before any load: the blank page's cleanups run, no event fires.
        val other = WebPageController()
        other.registry.addLifecycleCallback<WebPageController>(LifecycleEvent.webPageDidLeave) { _, _, _ -> log.add("never") }
        other.currentPage.document.addCleanup { log.add("other blank") }
        log.clear()
        other.destroy()
        assertEquals(listOf("other blank"), log)
    }

    @Test fun finishFiresOncePerPageAndCommitToo() {
        watchHost()
        pages.pageStarted("https://a.example/")
        assertTrue(pages.pageCommitted())
        assertFalse(pages.pageCommitted())
        assertTrue(pages.pageFinished())
        assertFalse(pages.pageFinished())
        assertEquals(listOf("webPageDidStart 1", "webPageDidCommit 1", "webPageDidFinish 1"), log)
    }

    @Test fun aMainDocumentFailureFailsThePageOnceAndTheErrorPageNeverFinishes() {
        watchHost()
        val page = pages.pageStarted("https://a.example/")!!
        // An image or a frame that failed is not the page.
        assertFalse(pages.pageFailed("https://a.example/logo.png", -6, "connection", isMainFrame = false))
        assertFalse(page.isFailed)
        assertTrue(pages.pageFailed("https://a.example/", -2, "host lookup"))
        assertFalse(pages.pageFailed("https://a.example/", -2, "host lookup"))
        // The web view reports its error page as committed and finished.
        assertFalse(pages.pageCommitted())
        assertFalse(pages.pageFinished())
        assertEquals(listOf("webPageDidStart 1", "webPageDidFail 1"), log)
        assertEquals(WebPageError(-2, "host lookup", "https://a.example/"), page.error)
        assertTrue(page.isFailed && !page.isFinished)
        assertSame(page, pages.currentPage)
    }

    @Test fun aFailureWithNoOpenLoadStartsANewPageFirst() {
        watchHost()
        val first = pages.pageStarted("https://a.example/")!!
        pages.pageFinished()
        first.document.addCleanup { log.add("a document") }
        // A link to an unreachable host: the failure arrives without a start.
        assertTrue(pages.pageFailed("https://down.example/", -2, "host lookup"))
        val second = pages.currentPage
        assertEquals(
            listOf("webPageDidStart 1", "webPageDidFinish 1", "webPageDidLeave 1", "a document", "webPageDidStart 2", "webPageDidFail 2"),
            log,
        )
        assertEquals(2, second.index)
        assertEquals("https://down.example/", second.url)
        assertEquals(WebPageLeaveReason.navigation, first.leaveReason)
        // Before the first load too.
        val other = WebPageController()
        assertTrue(other.pageFailed("https://down.example/", -2))
        assertEquals(1, other.currentPage.index)
        assertTrue(other.currentPage.isFailed)
    }

    @Test fun theStartOfALoadThatFailedFirstKeepsTheInferredPage() {
        watchHost()
        pages.pageStarted("https://a.example/")
        pages.pageFinished()
        // The failure arrives before the start: a page is inferred; the web view's own start for the same address follows.
        assertTrue(pages.pageFailed("https://down.example/", -2, "host lookup"))
        val inferred = pages.currentPage
        val adopted = pages.pageStarted("https://down.example/")
        assertSame(inferred, adopted)
        assertSame(inferred, pages.currentPage)
        assertFalse(inferred.isReload)
        // The error page reports "finished": nothing fires after the failure.
        assertFalse(pages.pageFinished("https://down.example/"))
        assertEquals(
            listOf("webPageDidStart 1", "webPageDidFinish 1", "webPageDidLeave 1", "webPageDidStart 2", "webPageDidFail 2"),
            log,
        )
        // A retry of the same address after the error page is a new load: a second page, a reload.
        val retry = pages.pageStarted("https://down.example/")!!
        assertEquals(3, retry.index)
        assertTrue(retry.isReload)
    }

    @Test fun aLoadAfterTheErrorPageIsNotSwallowedByTheInferredPage() {
        watchHost()
        pages.pageStarted("https://a.example/")
        pages.pageFinished()
        // A late failure for the address that is shown: a page is inferred for it.
        assertTrue(pages.pageFailed("https://a.example/", -2, "host lookup"))
        val failed = pages.currentPage
        assertEquals(2, failed.index)
        // The error page shows and finishes; the user then reloads the same address: a new load, not the failed page.
        assertFalse(pages.pageCommitted("https://a.example/"))
        assertFalse(pages.pageFinished("https://a.example/"))
        val reload = pages.pageStarted("https://a.example/")!!
        assertEquals(3, reload.index)
        assertTrue(reload.isReload)
        assertTrue(pages.pageFinished("https://a.example/"))
        assertTrue(log.contains("webPageDidLeave 2"))
        assertTrue(log.contains("webPageDidStart 3"))
        assertTrue(log.contains("webPageDidFinish 3"))
    }

    @Test fun aStartAfterTheErrorPageFinishedIsANewLoadNotTheInferredPage() {
        watchHost()
        pages.pageStarted("https://a.example/")
        pages.pageFinished()
        assertTrue(pages.pageFailed("https://down.example/", -2, "host lookup"))
        val inferred = pages.currentPage
        assertFalse(pages.pageFinished("https://down.example/")) // the error page's finish, before any start
        val next = pages.pageStarted("https://down.example/")!!
        assertEquals(inferred.index + 1, next.index)
        assertEquals(WebPageLeaveReason.reload, inferred.leaveReason)
    }

    @Test fun aCallBetweenTheFailureAndTheStartEndsTheChanceToAdoptTheInferredPage() {
        // A history update, a sub-resource error and a start for another address each make the start a new load.
        for (between in listOf<(WebPageController) -> Unit>(
            { it.historyUpdated("https://down.example/", false) },
            { it.pageFailed("https://down.example/img.png", -2, "image", false) },
        )) {
            val c = WebPageController()
            c.pageStarted("https://a.example/")
            c.pageFinished()
            assertTrue(c.pageFailed("https://down.example/", -2, "host lookup"))
            val inferred = c.currentPage
            between(c)
            val next = c.pageStarted("https://down.example/")!!
            assertEquals(inferred.index + 1, next.index)
            assertTrue(inferred.isLeft)
        }
        val c = WebPageController()
        c.pageStarted("https://a.example/")
        c.pageFinished()
        c.pageFailed("https://down.example/", -2)
        val inferred = c.currentPage
        val other = c.pageStarted("https://other.example/")!!
        assertEquals(inferred.index + 1, other.index)
        assertEquals(WebPageLeaveReason.navigation, inferred.leaveReason)
    }

    @Test fun destroyInsideTheStartBlockOfAnInferredFailureDoesNotFailTheLeftPage() {
        watchHost()
        pages.pageStarted("https://a.example/")
        pages.pageFinished()
        pages.registry.addLifecycleCallback<Any>(LifecycleEvent.webPageDidStart) { _, _, _ -> pages.destroy() }
        assertFalse(pages.pageFailed("https://down.example/", -2, "host lookup"))
        assertTrue(pages.isDestroyed)
        assertFalse(log.contains("webPageDidFail 2"))
        assertEquals(listOf("webPageDidStart 1", "webPageDidFinish 1", "webPageDidLeave 1", "webPageDidStart 2", "webPageDidLeave 2"), log)
    }

    @Test fun lifecycleInfoKeepsTheConstructorOfRelease150() {        // Release 1.5.0 built LifecycleInfo with these 15 parameters; a module compiled against it calls exactly this signature.
        val old = LifecycleInfo::class.java.getConstructor(
            LifecycleEvent::class.java, LifecycleTiming::class.java, Boolean::class.javaPrimitiveType, Size::class.java,
            java.lang.Boolean::class.java, java.lang.Float::class.java, Insets::class.java, java.lang.Boolean::class.java,
            java.lang.Integer::class.java, Boolean::class.javaPrimitiveType, Any::class.java, java.lang.Boolean::class.java,
            Any::class.java, String::class.java, Map::class.java,
        )
        val info = old.newInstance(LifecycleEvent.webPageDidStart, LifecycleTiming.afterSuper, false, null, null, null, null, null, null, false, null, null, null, null, null)
        assertNull(info.webPage)
        assertEquals(LifecycleEvent.webPageDidStart, info.event)
    }

    @Test fun aHistoryUpdateChangesTheAddressAndDoesNotEndThePage() {
        watchHost()
        val page = pages.pageStarted("https://a.example/start")!!
        page.document.addCleanup { log.add("document") }
        // The final address of a redirect, then a fragment and a pushState of the same document.
        pages.historyUpdated("https://a.example/final")
        pages.pageFinished()
        pages.historyUpdated("https://a.example/final#part")
        pages.historyUpdated("https://a.example/other")
        assertEquals(listOf("webPageDidStart 1", "webPageDidFinish 1"), log)
        assertSame(page, pages.currentPage)
        assertEquals("https://a.example/other", page.url)
        assertFalse(page.isReload)
        assertEquals(1, page.document.cleanupCount)
        // The web view names a reload.
        pages.historyUpdated("https://a.example/other", isReload = true)
        assertTrue(page.isReload)
        // A start at the address the page shows now is a reload.
        val next = pages.pageStarted("https://a.example/other")!!
        assertTrue(next.isReload)
        assertEquals(WebPageLeaveReason.reload, page.leaveReason)
        assertEquals(listOf("webPageDidStart 1", "webPageDidFinish 1", "webPageDidLeave 1", "document", "webPageDidStart 2"), log)
    }

    @Test fun aRedirectReportedAsASecondStartIsASecondPage() {
        watchHost()
        val first = pages.pageStarted("http://a.example/")!!
        first.document.addCleanup { log.add("first document") }
        val second = pages.pageStarted("https://a.example/")!!
        pages.pageFinished()
        pages.pageFinished()
        assertEquals(listOf("webPageDidStart 1", "webPageDidLeave 1", "first document", "webPageDidStart 2", "webPageDidFinish 2"), log)
        assertFalse(first.isFinished)
        assertEquals(WebPageLeaveReason.navigation, first.leaveReason)
        assertFalse(second.isReload)
    }

    @Test fun namedScopesEndByHandOnceAndWithThePageBeforeTheDocumentScope() {
        val page = pages.pageStarted("https://a.example/")!!
        assertSame(page.document, page.scope(WebPage.DOCUMENT))
        assertEquals("document", page.document.name)
        assertSame(page, page.document.page)
        val menu = page.scope("menu")
        assertSame(menu, page.scope("menu"))
        menu.addCleanup { log.add("menu 1") }
        menu.addCleanup { log.add("menu 2") }
        page.scope("player").addCleanup { log.add("player") }
        page.document.addCleanup { log.add("document") }
        assertEquals(listOf("menu", "player"), page.openScopeNames)
        // Ended by hand (a script unmounted its component): once, in the order added.
        assertTrue(page.endScope("menu"))
        assertFalse(page.endScope("menu"))
        assertTrue(menu.isEnded)
        assertEquals(listOf("menu 1", "menu 2"), log)
        // The same name opens a new scope.
        val again = page.scope("menu")
        assertTrue(again !== menu)
        again.addCleanup { log.add("menu again") }
        // The document scope ends with the page only.
        assertFalse(page.endScope(WebPage.DOCUMENT))
        assertFalse(page.document.isEnded)
        log.clear()
        pages.pageStarted("https://b.example/")
        assertEquals(listOf("player", "menu again", "document"), log)
        assertEquals(emptyList(), page.openScopeNames)
    }

    @Test fun cleanupsReplaceByKeyCancelAndCount() {
        val scope = pages.pageStarted("https://a.example/")!!.document
        scope.addCleanup("listener") { log.add("old") }
        scope.addCleanup("listener") { log.add("new") }
        val id = scope.addCleanup { log.add("cancelled by identifier") }
        scope.addCleanup("timer") { log.add("cancelled by key") }
        assertEquals(3, scope.cleanupCount)
        assertTrue(scope.cancelCleanup(identifier = id))
        assertTrue(scope.cancelCleanup(key = "timer"))
        assertFalse(scope.cancelCleanup(identifier = id))
        assertEquals(1, scope.cleanupCount)
        pages.destroy()
        assertEquals(listOf("new"), log)
        assertFalse(scope.cancelCleanup(key = "listener"))
    }

    @Test fun aCleanupAddedWhileThePageIsLeavingStillRunsOnce() {
        val page = pages.pageStarted("https://a.example/")!!
        pages.registry.addLifecycleCallback<Any>(LifecycleEvent.webPageDidLeave) { _, _, info ->
            // The leave reason is set, the scopes are still open.
            log.add("leave ${info.webPage?.leaveReason} ${info.webPage?.document?.isEnded}")
            info.webPage?.document?.addCleanup { log.add("added in leave") }
        }
        page.document.addCleanup {
            log.add("document")
            page.document.addCleanup { log.add("added in teardown") }
        }
        pages.destroy()
        assertEquals(listOf("leave destroyed false", "document", "added in teardown", "added in leave"), log)
    }

    @Test fun destroyInsideALeaveBlockLeavesThePageOnlyOnce() {
        val page = pages.pageStarted("https://a.example/")!!
        pages.registry.addLifecycleCallback<Any>(LifecycleEvent.webPageDidLeave) { _, _, info ->
            log.add("leave ${info.webPage?.leaveReason}")
            pages.destroy()
        }
        page.document.addCleanup { log.add("document") }
        assertNull(pages.pageStarted("https://b.example/"))
        assertEquals(WebPageLeaveReason.navigation, page.leaveReason)
        assertEquals(listOf("leave navigation", "document"), log)
    }

    @Test fun aPageStartedByALeaveBlockGetsItsOwnLeaveBeforeThePageThatWasAskedFor() {
        watchHost()
        pages.pageStarted("https://a.example/")
        var nested = 0
        pages.registry.addLifecycleCallback<Any>(LifecycleEvent.webPageDidLeave) { _, _, info ->
            if (info.timing == LifecycleTiming.afterSuper && nested++ == 0) {
                pages.pageStarted("https://login.example/")!!.document.addCleanup { log.add("login document") }
            }
        }
        val page = pages.pageStarted("https://b.example/")!!
        assertEquals(listOf("webPageDidStart 1", "webPageDidLeave 1", "webPageDidStart 2", "webPageDidLeave 2", "login document", "webPageDidStart 3"), log)
        assertSame(page, pages.currentPage)
        assertEquals(3, page.index)
    }

    @Test fun aLeaveBlockThatStartsAPageOnEveryLeaveDoesNotLoop() {
        watchHost()
        pages.pageStarted("https://a.example/")
        var calls = 0
        pages.registry.addLifecycleCallback<Any>(LifecycleEvent.webPageDidLeave) { _, _, info ->
            // The bound of 10 only keeps a wrong fix from hanging the test.
            if (info.timing == LifecycleTiming.afterSuper && ++calls <= 10) pages.pageStarted("https://login.example/")
        }
        val page = pages.pageStarted("https://b.example/")!!
        assertEquals(2, calls)
        assertEquals(listOf("webPageDidStart 1", "webPageDidLeave 1", "webPageDidStart 2", "webPageDidLeave 2", "webPageDidStart 3"), log)
        assertSame(page, pages.currentPage)
    }

    @Test fun aLeaveBlockThatAlwaysStartsAPageUsesNoIndexTwiceAndLeavesAndCleansEveryPageOnce() = restartFrom(fromLeave = true)

    @Test fun aCleanupThatAlwaysStartsAPageUsesNoIndexTwiceAndLeavesAndCleansEveryPageOnce() = restartFrom(fromLeave = false)

    /** Starts the next page from every leave block, or from every page's cleanup. */
    private fun restartFrom(fromLeave: Boolean) {
        val started = mutableListOf<Int>()
        val left = mutableListOf<Int>()
        val cleaned = mutableListOf<Int>()
        // The bound only keeps a wrong implementation from hanging the test.
        var calls = 0
        fun again(leaving: Boolean) { if (leaving == fromLeave && ++calls < 100) pages.pageStarted("https://login.example/") }
        pages.registry.addLifecycleCallback<Any>(LifecycleEvent.webPageDidStart) { _, _, info ->
            if (info.timing != LifecycleTiming.afterSuper) return@addLifecycleCallback
            val page = info.webPage!!
            started.add(page.index)
            page.document.addCleanup {
                cleaned.add(page.index)
                again(leaving = false)
            }
        }
        pages.registry.addLifecycleCallback<Any>(LifecycleEvent.webPageDidLeave) { _, _, info ->
            if (info.timing != LifecycleTiming.afterSuper) return@addLifecycleCallback
            left.add(info.webPage!!.index)
            again(leaving = true)
        }
        for (url in listOf("a", "b", "b", "c")) pages.pageStarted("https://$url.example/")
        pages.destroy()
        assertTrue(calls < 100)
        assertEquals(started.size, started.toSet().size, "indexes $started")
        assertEquals(started.sorted(), left.sorted())
        assertEquals(started.sorted(), cleaned.sorted())
    }

    private fun onLeave(body: (LifecycleInfo) -> Unit) {
        pages.registry.addLifecycleCallback<Any>(LifecycleEvent.webPageDidLeave) { _, _, info ->
            if (info.timing == LifecycleTiming.afterSuper) body(info)
        }
    }

    @Test fun aTornDownTargetOfAPagesOwnForwardHearsNothing() {
        pages.pageStarted("https://a.example/")
        val owner = Any()
        val other = LifecycleRegistry.of(owner)
        for (e in WebPageController.events) other.addLifecycleCallback<Any>(e) { _, _, _ -> log.add(e.name) }
        pages.currentPage.registry.forwardLifecycleEvents(other)
        other.runDealloc()
        pages.pageFinished()
        pages.pageStarted("https://b.example/")
        assertEquals(emptyList(), log)
    }

    @Test fun aThrowFromALeaveWithinALeaveDoesNotBlockTheNextStart() {
        pages.pageStarted("https://a.example/")
        onLeave { if (it.webPage?.index == 1) pages.pageStarted("https://login.example/") }
        onLeave {
            if (it.webPage?.index == 1) pages.pageStarted("https://other.example/")
            if (it.webPage?.index == 2) error("boom")
        }
        assertFailsWith<IllegalStateException> { pages.pageStarted("https://b.example/") }
        assertEquals("https://c.example/", pages.pageStarted("https://c.example/")?.url)
    }

    @Test fun aThrowFromTheLeaveOfAPageALeaveBlockStartedDoesNotBlockTheNextStart() {
        pages.pageStarted("https://a.example/")
        onLeave {
            if (it.webPage?.index == 1) pages.pageStarted("https://login.example/")
            if (it.webPage?.index == 2) error("boom")
        }
        assertFailsWith<IllegalStateException> { pages.pageStarted("https://b.example/") }
        assertEquals("https://c.example/", pages.pageStarted("https://c.example/")?.url)
    }

    @Test fun afterACleanupThrewAPageALaterLeaveBlockStartsIsNotDropped() {
        pages.pageStarted("https://a.example/")!!.document.addCleanup { error("boom") }
        assertFailsWith<IllegalStateException> { pages.pageStarted("https://b.example/") }
        pages.pageStarted("https://c.example/")
        onLeave { if (it.webPage?.index == 2) pages.pageStarted("https://login.example/") }
        assertEquals(4, pages.pageStarted("https://d.example/")?.index)
    }

    /** A known limit: onPageFinished of a cancelled or #fragment navigation is taken for the loading page's finish. */
    @Test fun limitTheFinishOfAnotherNavigationFinishesTheLoadingPage() {
        watchHost()
        val page = pages.pageStarted("https://p.example/")!!
        assertTrue(pages.pageFinished("https://x.example/"))
        assertFalse(pages.pageFinished("https://p.example/"))
        assertEquals(listOf("webPageDidStart 1", "webPageDidFinish 1"), log)
        assertEquals("https://p.example/", page.url)
    }

    @Test fun twoLeaveBlocksThatEachStartAPageDoNotRecurse() {
        watchHost()
        pages.pageStarted("https://a.example/")
        var calls = 0
        fun start() { if (++calls < 50) pages.pageStarted("https://login.example/") }
        onLeave { start() }
        onLeave { start() }
        val page = pages.pageStarted("https://b.example/")!!
        assertTrue(calls < 50)
        assertEquals(listOf("webPageDidStart 1", "webPageDidLeave 1", "webPageDidStart 2", "webPageDidLeave 2", "webPageDidStart 3", "webPageDidLeave 3", "webPageDidStart 4"), log)
        assertSame(page, pages.currentPage)
    }

    @Test fun thePageALeaveBlockStartedIsLeftForANavigation() {
        pages.pageStarted("https://a.example/")
        val reasons = mutableListOf<WebPageLeaveReason?>()
        var nested = 0
        onLeave { info ->
            reasons.add(info.webPage!!.leaveReason)
            if (nested++ == 0) pages.pageStarted("https://b.example/")
        }
        pages.pageStarted("https://b.example/")
        assertEquals(listOf<WebPageLeaveReason?>(WebPageLeaveReason.navigation, WebPageLeaveReason.navigation), reasons)
    }

    @Test fun aLeaveBlockThatThrowsKeepsTheCleanupsAndDoesNotBlockLaterPages() {
        val cleaned = mutableListOf<Int>()
        pages.pageStarted("https://a.example/")!!.document.addCleanup { cleaned.add(1) }
        var calls = 0
        onLeave {
            if (++calls == 1) pages.pageStarted("https://login.example/")!!.document.addCleanup { cleaned.add(2) }
            else if (calls == 2) error("boom")
        }
        assertFailsWith<IllegalStateException> { pages.pageStarted("https://b.example/") }
        assertEquals(listOf(1, 2), cleaned)
        assertTrue(pages.pageStarted("https://c.example/") != null)
    }

    @Test fun destroyInsideTheSecondLeaveEndsIt() {
        val cleaned = mutableListOf<Int>()
        pages.pageStarted("https://a.example/")
        var calls = 0
        onLeave {
            if (++calls == 1) pages.pageStarted("https://login.example/")!!.document.addCleanup { cleaned.add(2) }
            else pages.destroy()
        }
        assertNull(pages.pageStarted("https://b.example/"))
        assertEquals(2, calls)
        assertEquals(listOf(2), cleaned)
    }

    @Test fun aFailureForEitherAddressOfAFailedPageIsTheSameFailure() {
        pages.pageStarted("http://a.example/")
        assertTrue(pages.pageFailed("https://a.example/", -1, "x"))
        assertFalse(pages.pageFailed("http://a.example/", -1, "x"))
        assertFalse(pages.pageFailed("https://a.example/", -1, "x"))
        assertEquals(1, pages.currentPage.index)
    }

    @Test fun aFailureAfterTheFailedPageFinishedIsANewPage() {
        watchHost()
        pages.pageStarted("https://a.example/")
        assertTrue(pages.pageFailed("https://a.example/", -1, "x"))
        assertFalse(pages.pageFinished())
        assertTrue(pages.pageFailed("https://a.example/", -1, "x"))
        assertEquals(listOf("webPageDidStart 1", "webPageDidFail 1", "webPageDidLeave 1", "webPageDidStart 2", "webPageDidFail 2"), log)
    }

    @Test fun aHostTornDownBeforeDestroyStillHearsTheLastLeave() {
        watchHost()
        pages.pageStarted("https://a.example/")
        pages.registry.runDealloc()
        pages.destroy()
        assertEquals(listOf("webPageDidStart 1", "webPageDidLeave 1"), log)
    }

    @Test fun withoutAHostTheControllerIsTheOwnerAndTwoControllersStayApart() {
        val a = WebPageController()
        val b = WebPageController()
        a.registry.addLifecycleCallback<WebPageController>(LifecycleEvent.webPageDidStart) { owner, _, _ -> log.add("a ${owner === a}") }
        b.registry.addLifecycleCallback<WebPageController>(LifecycleEvent.webPageDidStart) { owner, _, _ -> log.add("b ${owner === b}") }
        a.pageStarted("https://a.example/")
        assertEquals(listOf("a true"), log)
        assertSame(LifecycleRegistry.of(a), a.registry)
        assertSame(LifecycleRegistry.of(host), pages.registry)
    }

    @Test fun theNewEventsAreAppendedAfterTheReleasedOnes() {
        val names = LifecycleEvent.values().map { it.name }
        assertEquals("didTouchOutside", names[names.size - 6])
        assertEquals(WebPageController.events.map { it.name }, names.takeLast(5))
    }

    @Test fun afterAFailedPageAFailureForAnotherAddressWithNoStartIsAPageOfItsOwn() {
        val pages = WebPageController()
        pages.pageStarted("https://a.example/")
        assertTrue(pages.pageFailed("https://a.example/", -2))
        assertFalse(pages.pageFailed("https://a.example/", -2))
        assertFalse(pages.pageFailed(null, -2))
        assertTrue(pages.pageFailed("https://b.example/", -11))
        assertEquals(2, pages.currentPage.index)
        assertEquals("https://b.example/", pages.currentPage.url)
        assertSame(pages.currentPage, pages.pageStarted("https://b.example/"))
        assertEquals(2, pages.currentPage.index)
    }
}
