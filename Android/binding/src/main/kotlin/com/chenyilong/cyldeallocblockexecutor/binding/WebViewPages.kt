package com.chenyilong.cyldeallocblockexecutor.binding

import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebView
import androidx.annotation.RequiresApi
import com.chenyilong.cyldeallocblockexecutor.LifecycleRegistry
import com.chenyilong.cyldeallocblockexecutor.WebPage
import com.chenyilong.cyldeallocblockexecutor.WebPageController
import java.util.WeakHashMap

/**
 * The page lifecycle of one `android.webkit.WebView`: every page that loads gets its own owner object ([currentPage], a
 * `WebPage`), the web page events fire (`webPageDidStart`, `webPageDidCommit`, `webPageDidFinish`, `webPageDidFail`,
 * `webPageDidLeave`) and what was registered for a page is released when the page is left: a navigation, a reload or [onDestroy].
 *
 * It never sets or replaces the web view's `WebViewClient`. The app's own client forwards its callbacks to the methods of the
 * same name here, and keeps doing whatever else it does:
 *
 * - `onPageStarted(view, url, favicon)`: [onPageStarted];
 * - `onPageCommitVisible(view, url)`: [onPageCommitVisible] (optional; without it `webPageDidCommit` never fires);
 * - `onPageFinished(view, url)`: [onPageFinished];
 * - `onReceivedError(view, request, error)`: [onReceivedError];
 * - `doUpdateVisitedHistory(view, url, isReload)`: [doUpdateVisitedHistory] (optional; it keeps the page's address current);
 * - before `WebView.destroy()`: [onDestroy], or pass the `Activity` / `Fragment` to `AndroidBinding.observeWebView`.
 *
 * Blocks go on `LifecycleRegistry.of(webView)` for every page of the web view, or on `LifecycleRegistry.of(binding.currentPage)`
 * for one page; cleanups of the JavaScript side go on `currentPage.document`. Get one with `AndroidBinding.observeWebView`.
 * The web view is not held: this object keeps only its registry, which holds it weakly. Main thread only, as the callbacks are.
 */
class WebViewPageBinding internal constructor(webView: WebView, internal val number: Int) {
    /** The state machine behind the binding (`:core`, no Android type). */
    val pages: WebPageController = WebPageController(webView)

    /** The registry of the web view: blocks added here run for the events of every page. */
    val registry: LifecycleRegistry get() = pages.registry

    /** The page that is shown; index 0 is the blank page before the first load. */
    val currentPage: WebPage get() = pages.currentPage

    /** True after [onDestroy]. */
    val isDestroyed: Boolean get() = pages.isDestroyed

    /** Forward `WebViewClient.onPageStarted`: the page before is left, a new page starts. */
    fun onPageStarted(url: String?) {
        pages.pageStarted(url)
    }

    /** Forward `WebViewClient.onPageCommitVisible` (API 23). */
    fun onPageCommitVisible(url: String?) {
        pages.pageCommitted(url)
    }

    /** Forward `WebViewClient.onPageFinished`. Repeated calls and the call for an error page fire nothing. */
    fun onPageFinished(url: String?) {
        pages.pageFinished(url)
    }

    /**
     * Forward `WebViewClient.onReceivedError(view, request, error)` (API 23). Only a failure of the main frame fails the page;
     * true when it did.
     */
    @RequiresApi(23)
    fun onReceivedError(request: WebResourceRequest?, error: WebResourceError?): Boolean = onReceivedError(
        request?.isForMainFrame ?: true,
        error?.errorCode ?: 0,
        error?.description?.toString(),
        request?.url?.toString(),
    )

    /**
     * The same with plain values. The old `WebViewClient.onReceivedError(view, errorCode, description, failingUrl)` reports the
     * main frame only: forward it with [isForMainFrame] true. True when the page failed.
     */
    fun onReceivedError(isForMainFrame: Boolean, errorCode: Int, description: String?, failingUrl: String?): Boolean =
        pages.pageFailed(failingUrl, errorCode, description, isForMainFrame)

    /** Forward `WebViewClient.doUpdateVisitedHistory`: the page's address follows redirects, fragments and `pushState`; the page is not left. */
    fun doUpdateVisitedHistory(url: String?, isReload: Boolean) = pages.historyUpdated(url, isReload)

    /** Call before `WebView.destroy()`: the current page is left and its blocks run. A second call does nothing. */
    fun onDestroy() = pages.destroy()
}

private val webViewBindings = WeakHashMap<WebView, WebViewPageBinding>()
private var nextWebViewBindingNumber = 1

/**
 * The page lifecycle of [webView], created on first use (one per web view). Nothing is installed on the web view: forward the
 * callbacks of your `WebViewClient` to the returned [WebViewPageBinding].
 *
 * With an [owner] (the `Activity` or `Fragment` that shows the web view, or any object with teardown blocks), the binding's
 * `onDestroy()` runs with the owner's teardown, so the last page is released without a call of your own. `AndroidBinding.install`
 * runs an activity's teardown blocks from the platform's `Activity.onDestroy`, that is during your `super.onDestroy()` call:
 * before or after your `WebView.destroy()`, depending on where you call `super`. To release the page at a point you choose,
 * call `onDestroy()` yourself (calling both is fine).
 */
fun AndroidBinding.observeWebView(webView: WebView, owner: Any? = null): WebViewPageBinding {
    val binding = synchronized(webViewBindings) { webViewBindings.getOrPut(webView) { WebViewPageBinding(webView, nextWebViewBindingNumber++) } }
    if (owner != null) {
        // The block holds the binding, not the web view. One key per web view: observing again replaces the block.
        LifecycleRegistry.of(owner).addDeallocCallback<Any>(key = "cyl.webview.${binding.number}") { _, _, _ -> binding.onDestroy() }
    }
    return binding
}
