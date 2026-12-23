package com.chenyilong.cyldeallocblockexecutor.binding

import android.app.Application
import android.net.Uri
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import com.chenyilong.cyldeallocblockexecutor.LifecycleRegistry
import com.chenyilong.cyldeallocblockexecutor.WebPageController
import com.chenyilong.cyldeallocblockexecutor.WebPageLeaveReason
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertSame
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class WebViewPagesTest {
    private lateinit var app: Application
    private val log = mutableListOf<String>()

    @Before fun setUp() {
        app = ApplicationProvider.getApplicationContext()
        AndroidBinding.install(app)
        log.clear()
    }

    private fun watch(webView: WebView) {
        for (e in WebPageController.events) {
            LifecycleRegistry.of(webView).addLifecycleCallback<WebView>(e) { owner, _, info ->
                assertSame(webView, owner)
                log.add("${e.name} ${info.webPage?.index}")
            }
        }
    }

    private fun request(url: String, mainFrame: Boolean) = object : WebResourceRequest {
        override fun getUrl(): Uri = Uri.parse(url)
        override fun isForMainFrame(): Boolean = mainFrame
        override fun isRedirect(): Boolean = false
        override fun hasGesture(): Boolean = false
        override fun getMethod(): String = "GET"
        override fun getRequestHeaders(): Map<String, String> = emptyMap()
    }

    @Test fun oneBindingPerWebViewAndTheClientIsNotReplaced() {
        val webView = WebView(app)
        val client = WebViewClient()
        webView.webViewClient = client
        val binding = AndroidBinding.observeWebView(webView)
        assertSame(binding, AndroidBinding.observeWebView(webView))
        assertTrue(binding !== AndroidBinding.observeWebView(WebView(app)))
        assertSame(client, webView.webViewClient)
        assertSame(LifecycleRegistry.of(webView), binding.registry)
        assertEquals(0, binding.currentPage.index)
    }

    @Test fun forwardedCallbacksFireThePageEventsOnTheWebViewAndReleaseEachPageOnce() {
        val webView = WebView(app)
        watch(webView)
        val binding = AndroidBinding.observeWebView(webView)
        // The app's own client forwards; the binding sets none.
        val client = object : WebViewClient() {
            override fun onPageStarted(view: WebView?, url: String?, favicon: android.graphics.Bitmap?) = binding.onPageStarted(url)
            override fun onPageCommitVisible(view: WebView?, url: String?) = binding.onPageCommitVisible(url)
            override fun onPageFinished(view: WebView?, url: String?) = binding.onPageFinished(url)
            override fun doUpdateVisitedHistory(view: WebView?, url: String?, isReload: Boolean) = binding.doUpdateVisitedHistory(url, isReload)
        }
        client.onPageStarted(webView, "https://a.example/", null)
        client.doUpdateVisitedHistory(webView, "https://a.example/", false)
        client.onPageCommitVisible(webView, "https://a.example/")
        client.onPageFinished(webView, "https://a.example/")
        client.onPageFinished(webView, "https://a.example/")
        val first = binding.currentPage
        first.document.addCleanup { log.add("a document") }
        LifecycleRegistry.of(first).addDeallocCallback<Any> { _, _, _ -> log.add("a page") }
        // A fragment change of the same document keeps the page.
        client.doUpdateVisitedHistory(webView, "https://a.example/#part", false)
        assertSame(first, binding.currentPage)
        // A navigation, then a reload of it, then the destruction.
        client.onPageStarted(webView, "https://b.example/", null)
        val second = binding.currentPage
        second.document.addCleanup { log.add("b document") }
        client.onPageFinished(webView, "https://b.example/")
        client.onPageStarted(webView, "https://b.example/", null)
        client.doUpdateVisitedHistory(webView, "https://b.example/", true)
        val third = binding.currentPage
        third.document.addCleanup { log.add("c document") }
        binding.onDestroy()
        binding.onDestroy()
        client.onPageFinished(webView, "https://b.example/")
        assertEquals(
            listOf(
                "webPageDidStart 1", "webPageDidCommit 1", "webPageDidFinish 1",
                "webPageDidLeave 1", "a document", "a page",
                "webPageDidStart 2", "webPageDidFinish 2",
                "webPageDidLeave 2", "b document",
                "webPageDidStart 3",
                "webPageDidLeave 3", "c document",
            ),
            log,
        )
        assertEquals(WebPageLeaveReason.navigation, first.leaveReason)
        assertEquals(WebPageLeaveReason.reload, second.leaveReason)
        assertEquals(WebPageLeaveReason.destroyed, third.leaveReason)
        assertTrue(third.isReload && binding.isDestroyed)
    }

    @Test fun onlyAMainFrameErrorFailsThePage() {
        val webView = WebView(app)
        watch(webView)
        val binding = AndroidBinding.observeWebView(webView)
        binding.onPageStarted("https://a.example/")
        // A null error stands for the platform object, which a test cannot create: the code is 0.
        assertFalse(binding.onReceivedError(request("https://a.example/logo.png", mainFrame = false), null))
        assertTrue(binding.onReceivedError(request("https://a.example/", mainFrame = true), null))
        assertFalse(binding.onReceivedError(true, WebViewClient.ERROR_HOST_LOOKUP, "again", "https://a.example/"))
        binding.onPageFinished("https://a.example/")
        assertEquals(listOf("webPageDidStart 1", "webPageDidFail 1"), log)
        assertEquals("https://a.example/", binding.currentPage.error?.url)
        // The old callback with plain values, for a load whose start was not reported.
        val other = AndroidBinding.observeWebView(WebView(app))
        assertTrue(other.onReceivedError(true, WebViewClient.ERROR_HOST_LOOKUP, "host lookup", "https://down.example/"))
        assertEquals(WebViewClient.ERROR_HOST_LOOKUP, other.currentPage.error?.code)
        assertEquals("host lookup", other.currentPage.error?.description)
        assertEquals(1, other.currentPage.index)
    }

    @Test fun anOwnerActivityDestroysTheBindingWithItsTeardown() {
        lateinit var binding: WebViewPageBinding
        ActivityScenario.launch(HostActivity::class.java).use { s ->
            s.onActivity { a ->
                val webView = WebView(a)
                watch(webView)
                binding = AndroidBinding.observeWebView(webView, owner = a)
                // Observing again replaces the owner's block: one teardown call.
                assertSame(binding, AndroidBinding.observeWebView(webView, owner = a))
                binding.onPageStarted("https://a.example/")
                binding.currentPage.document.addCleanup { log.add("document") }
            }
            assertFalse(binding.isDestroyed)
        }
        assertTrue(binding.isDestroyed)
        assertEquals(listOf("webPageDidStart 1", "webPageDidLeave 1", "document"), log)
    }

    @Test fun aDestroyedBindingLeavesNoBlockOnItsOwner() {
        val owner = Any()
        val binding = AndroidBinding.observeWebView(WebView(app), owner = owner)
        assertEquals(1, LifecycleRegistry.of(owner).blockCount)
        binding.onDestroy()
        assertEquals(0, LifecycleRegistry.of(owner).blockCount)
    }

    @Test fun aWebViewObservedAgainAfterItsOwnerIsGoneGetsALiveBinding() {
        val webView = WebView(app)
        watch(webView)
        val first = Any()
        val old = AndroidBinding.observeWebView(webView, owner = first)
        LifecycleRegistry.of(first).runDealloc()
        assertTrue(old.isDestroyed)
        val binding = AndroidBinding.observeWebView(webView, owner = Any())
        assertFalse(binding.isDestroyed)
        binding.onPageStarted("https://a.example/")
        assertEquals(listOf("webPageDidStart 1"), log)
        assertSame(binding, AndroidBinding.observeWebView(webView))
    }

    @Test fun theOwnerBeforeNoLongerDestroysTheBindingOfAReusedWebView() {
        val webView = WebView(app)
        watch(webView)
        val first = Any()
        val second = Any()
        val binding = AndroidBinding.observeWebView(webView, owner = first)
        assertSame(binding, AndroidBinding.observeWebView(webView, owner = second))
        binding.onPageStarted("https://a.example/")
        LifecycleRegistry.of(first).runDealloc()
        assertFalse(binding.isDestroyed)
        // A call without an owner keeps the current one.
        AndroidBinding.observeWebView(webView)
        LifecycleRegistry.of(second).runDealloc()
        assertTrue(binding.isDestroyed)
        assertEquals(listOf("webPageDidStart 1", "webPageDidLeave 1"), log)
    }

    // Recorded on an Android emulator (2026-12-23), a self-signed page: onReceivedSslError, then onPageFinished; no
    // onPageStarted and no onReceivedError. The app forwards the SSL callback to onReceivedError(isForMainFrame, ...).
    @Test fun anSslErrorForwardedByTheAppFailsThePageAndTheFinishAfterItIsIgnored() {
        val webView = WebView(app)
        watch(webView)
        val binding = AndroidBinding.observeWebView(webView)
        binding.onPageStarted("https://a.example/")
        binding.onPageFinished("https://a.example/")
        for (url in listOf("https://bad.example/", "https://worse.example/")) {
            log.clear()
            assertTrue(binding.onReceivedError(true, WebViewClient.ERROR_FAILED_SSL_HANDSHAKE, "SSL error 3", url))
            binding.onPageFinished(url)
            val page = binding.currentPage.index
            assertEquals(listOf("webPageDidLeave ${page - 1}", "webPageDidStart $page", "webPageDidFail $page"), log)
        }
    }
}
