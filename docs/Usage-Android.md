# Android usage / Android 使用详解

中英文对照：每段先中文，后英文。代码只写一份。
Chinese first, English second, in every pair. Code is written once.

Reference / 参考: [Cross-Platform-API.md](Cross-Platform-API.md) (every row and its test / 每一行及其测试), [Lifecycle-Callbacks.md](Lifecycle-Callbacks.md) (iOS design / iOS 设计).

## Install / 安装

| 中文 | English |
|:--|:--|
| 1.5.0 起核心和绑定也发布在 Maven Central（`io.github.chenyilong`），不再需要 JitPack；JitPack 仍可用。Maven Central 发布来自 GitHub Actions 与 `docs/Publishing-Platforms.md` 的流程。 | Since 1.5.0 the core and the binding are also on Maven Central (`io.github.chenyilong`), so JitPack is no longer needed; JitPack still works. The Central release comes from the GitHub Actions flow of `docs/Publishing-Platforms.md`. |
| 通过 JitPack 依赖核心（纯 Kotlin）。要自动触发 `Activity` / `Fragment` 事件，再加 `binding` 模块并在 `Application.onCreate` 里调用一次 `AndroidBinding.install`。 | Depend on the core (pure Kotlin) through JitPack. For automatic `Activity` / `Fragment` events also add the `binding` module and call `AndroidBinding.install` once in `Application.onCreate`. |

```kotlin
dependencies {
    // Maven Central (mavenCentral() is in every default repositories block).
    implementation("io.github.chenyilong:cyl-dealloc-block-executor-core:1.6.1")
    implementation("io.github.chenyilong:cyl-dealloc-block-executor-android:1.6.1")
    // or JitPack (add maven("https://jitpack.io")):
    // implementation("com.github.ChenYilong.CYLDeallocBlockExecutor:cyl-dealloc-block-executor-core:<commit or tag>")
    // implementation("com.github.ChenYilong.CYLDeallocBlockExecutor:cyl-dealloc-block-executor-android:<commit or tag>")
}
// Application.onCreate
AndroidBinding.install(this)
```

## Basic use / 基本用法

| 中文 | English |
|:--|:--|
| 每个对象一个注册表（按对象身份，不是 `equals`）。块收到 `owner`、自己的标识和 `info`。事件名与 iOS 相同；`Activity` / `Fragment` 的 `onStart` 对应 `viewWillAppear`，`onResume` 对应 `viewIsAppearing`，首帧绘制后是 `viewDidAppear`。 | One registry per object (by identity, not `equals`). A block gets `owner`, its own identifier and `info`. Event names match iOS: `onStart` is `viewWillAppear`, `onResume` is `viewIsAppearing`, the first drawn frame is `viewDidAppear`. |
| Android 与 iOS 的差异：应用回到前台会再次触发出现事件；`viewWillLayoutSubviews`、`viewLayoutMarginsDidChange` 没有对应来源。销毁块在 `onDestroy` 运行，是确定的，不是 GC 事件。 | Android differs from iOS: returning from the background fires the appear events again; `viewWillLayoutSubviews` and `viewLayoutMarginsDidChange` have no source. Teardown blocks run in `onDestroy`: deterministic, not a GC event. |
| 存入的块不要捕获 owner，请使用传入的 `owner` 参数。注册表保存在静态表里，捕获了 owner 的生命周期块或自定义事件块会让它一直无法回收（销毁后也一样：销毁时只移除销毁块）。 | Do not capture the owner in a stored block; use the `owner` parameter. Registries live in a static map, so a lifecycle or custom-event block that captures its owner keeps it from being collected, even after destroy (teardown removes only the teardown blocks). |

```kotlin
val registry = LifecycleRegistry.of(activity)

registry.addLifecycleCallback<MainActivity>(LifecycleEvent.viewWillAppear) { owner, id, info -> /* ... */ }

// Run once, replace by key, re-arm by key
registry.addLifecycleCallback<MainActivity>(
    LifecycleEvent.viewDidLayoutSubviews, timing = LifecycleTiming.end, invokeOnce = true, key = "layout",
) { owner, _, _ -> owner.setUpBadges() }
registry.rearmLifecycleCallback("layout")

// Teardown block (iOS: cylWillDealloc)
registry.addDeallocCallback<MainActivity>(key = "theme") { owner, _, _ -> ThemeCenter.remove(owner) }

registry.cancelLifecycleCallback(key = "layout")
registry.cancelAllLifecycleCallbacks(LifecycleEvent.viewWillAppear)   // blocks without a key only
```

| 中文 | English |
|:--|:--|
| 没有 `Activity` 的自定义类（如 CYLTabBarController 的 Android 核心）自己派发：`setManualLifecycleDispatch(true, …)`，再在需要的位置 `invokeLifecycleCallbacks(event, timing)`。 | A class that is not an `Activity` (such as CYLTabBarController's Android core) dispatches itself: `setManualLifecycleDispatch(true, …)`, then `invokeLifecycleCallbacks(event, timing)` where it needs to. |

```kotlin
registry.setManualLifecycleDispatch(true, setOf(LifecycleEvent.viewDidLayoutSubviews), setOf(LifecycleTiming.end))
registry.invokeLifecycleCallbacks(LifecycleEvent.viewDidLayoutSubviews, LifecycleTiming.end)
```

## Web pages / 网页（WebView）

| 中文 | English |
|:--|:--|
| `WebView` 里每个加载的页面都有自己的 owner 对象 `WebPage`（刷新也算新页面）。页面事件有五个：`webPageDidStart`、`webPageDidCommit`、`webPageDidFinish`、`webPageDidFail`、`webPageDidLeave`；`info.webPage` 是对应页面（地址 `url`、`isReload`、`error`、`leaveReason`）。页面离开（导航、刷新、WebView 销毁）时，先触发 `webPageDidLeave`，再结束它的作用域，最后执行它的销毁块，各执行一次。 | Every page a `WebView` loads has its own owner object, a `WebPage` (a reload is a new page). Five events: `webPageDidStart`, `webPageDidCommit`, `webPageDidFinish`, `webPageDidFail`, `webPageDidLeave`; `info.webPage` is the page (`url`, `isReload`, `error`, `leaveReason`). When a page is left (a navigation, a reload, the destruction of the web view), `webPageDidLeave` fires, then its scopes end, then its teardown blocks run, each once. |
| 本库不会设置或替换你的 `WebViewClient`：由你自己的 client 把回调转发给 `AndroidBinding.observeWebView(webView)` 返回的 `WebViewPageBinding`（同名方法）。`onPageCommitVisible` 与 `doUpdateVisitedHistory` 可选：不转发前者就没有 `webPageDidCommit`，不转发后者则页面地址不随重定向、锚点、`pushState` 更新。 | The library never sets or replaces your `WebViewClient`: your own client forwards its callbacks to the `WebViewPageBinding` that `AndroidBinding.observeWebView(webView)` returns (methods of the same names). `onPageCommitVisible` and `doUpdateVisitedHistory` are optional: without the first there is no `webPageDidCommit`; without the second the page's address does not follow redirects, fragments and `pushState`. |
| HTML / JavaScript 一侧：为页面文档保存的原生状态（脚本通过桥注册的监听、定时器等）注册到 `currentPage.document`，文档作用域在页面离开时结束。脚本里更早结束的部分（挂载后又卸载的组件）可用具名作用域 `page.scope(name)`，由 `page.endScope(name)` 结束；未结束的具名作用域随页面结束，先于文档作用域。本库不向页面注入脚本，也不添加 JavaScript 接口：由应用自己的桥调用这些方法。清理块不应抛出异常：其后的清理块不会执行。 | The HTML / JavaScript side: native state kept for the page's document (listeners a script registered through a bridge, timers) is registered on `currentPage.document`; the document scope ends when the page is left. A part of the script that ends earlier (a component that is mounted and unmounted) uses a named scope, `page.scope(name)`, ended by `page.endScope(name)`; named scopes still open end with the page, before the document scope. The library injects no script and adds no JavaScript interface: the app's own bridge calls these methods. A cleanup must not throw: the cleanups after it do not run. |
| 规则：每次 `onPageStarted` 都是新页面（重定向若被报告为第二次开始，也是第二个页面；例外：紧接在一次“未报告开始”的主文档失败之后、地址相同的开始属于同一次加载，沿用失败时建立的页面，不触发任何事件，也不算刷新；中间若有任何其他回调，例如错误页的提交或完成，则是新加载）；`webPageDidFinish` 每页一次，失败后不再触发（WebView 会为错误页再报一次“完成”）；只有主文档失败才算页面失败，子资源失败忽略；同一次失败的第二次报告（地址相同或没有地址，且错误页尚未完成）忽略；当前页面已完成后才报告的主文档失败，或当前页面失败后另一个地址的失败，属于一次未报告开始的加载，会先开始一个新页面；起始地址与上一页面当前地址相同的页面记为刷新。核心类 `WebPageController` 不含 Android 类型，可在 JVM 上直接使用和测试。已在 Android 模拟器（API 37，系统 WebView）上用真实 WebView 验证（2026-12-13）：加载、导航、刷新、主文档失败、失败后再导航、销毁的事件顺序与上述规则一致；WebView 有时先报告 `onPageFinished` 再报告 `onPageCommitVisible`（`loadDataWithBaseURL` 的加载、返回历史页面、以及一次首次网络加载中都出现过），这样的页面 `webPageDidFinish` 先于 `webPageDidCommit`，不要依赖 commit 在 finish 之前；另测：网络加载、重定向（只报告一次开始，地址为最终地址）、`goBack`（新页面）、域名解析失败（先开始再错误）；失败的页面不触发 `webPageDidCommit` 与 `webPageDidFinish`。 | Rules: every `onPageStarted` is a new page (a redirect reported as a second start is a second page; one exception: a start for the same address that comes right after a main-document failure whose start was not reported is the same load and keeps the page the failure started, with nothing fired and no reload; any other callback in between, such as the error page's commit or finish, makes it a new load); `webPageDidFinish` fires once per page and never after a failure (a web view reports "finished" for its error page too); only a failure of the main document fails the page, a sub-resource is ignored; a second report of the same failure (the same address, or none, before the error page finished) is ignored; a main-document failure reported after the current page finished, or after it failed for another address, belongs to a load whose start was not reported, so a new page is started for it first; a page that starts at the address the page before it shows counts as a reload. The core class `WebPageController` has no Android type and can be used and tested on the JVM. Verified with a real WebView on an Android emulator (API 37, the system WebView, 2026-12-13): the event order for a load, a navigation, a reload, a main-document failure, a navigation after the failure and the destruction matches the rules above. The web view sometimes reports `onPageFinished` before `onPageCommitVisible` (seen for `loadDataWithBaseURL` loads, a back navigation and one first network load), so for such a page `webPageDidFinish` comes before `webPageDidCommit`: do not rely on commit coming before finish. Also run: network loads, a redirect (one start, at the final address), `goBack` (a new page), a DNS failure (start, then the error); a failed page fires neither `webPageDidCommit` nor `webPageDidFinish`. |

```kotlin
val pages = AndroidBinding.observeWebView(webView, owner = activity)   // owner: onDestroy() runs with the activity's teardown

webView.webViewClient = object : WebViewClient() {                      // your client; the library sets none
    private val sslFailed = mutableSetOf<String>()         // the addresses with a certificate failure since the last start
    override fun onPageStarted(view: WebView, url: String?, favicon: Bitmap?) {
        sslFailed.clear()
        pages.onPageStarted(url)
    }
    override fun onPageCommitVisible(view: WebView, url: String?) = pages.onPageCommitVisible(url)
    override fun onPageFinished(view: WebView, url: String?) {
        if (url != null && sslFailed.remove(url)) {
            // An SSL failure of the page itself: it never sends a start, so report one, then the failure.
            pages.onPageStarted(url)
            pages.onReceivedError(true, WebViewClient.ERROR_FAILED_SSL_HANDSHAKE, "SSL error", url)
        }
        pages.onPageFinished(url)
    }
    override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
        pages.onReceivedError(request, error)
    }
    // An SSL failure calls neither onPageStarted nor onReceivedError, only this, then onPageFinished. It also comes for
    // sub-resources, whose address onPageFinished never has: so only remember it here.
    override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: SslError) {
        handler.cancel()
        sslFailed.add(error.url)
    }
    override fun doUpdateVisitedHistory(view: WebView, url: String?, isReload: Boolean) = pages.doUpdateVisitedHistory(url, isReload)
}

// Every page of this web view
LifecycleRegistry.of(webView).addLifecycleCallback<WebView>(LifecycleEvent.webPageDidFail) { _, _, info ->
    showError(info.webPage?.error)
}

// The current page only: released when it is left (navigation, reload, destroy)
pages.currentPage.document.addCleanup(key = "listener.resize") { bridge.removeListener("resize") }
pages.currentPage.scope("player").addCleanup { player.release() }
pages.currentPage.endScope("player")                                    // the script unmounted its player
LifecycleRegistry.of(pages.currentPage).addDeallocCallback<WebPage> { page, _, _ -> log("left ${page.url}") }

pages.onDestroy()                                                       // before webView.destroy()
// A web view used again (a list, a pool) needs a new observeWebView call: the binding of before stays destroyed.
```

`shouldOverrideUrlLoading` 返回 true 而取消的主框架导航、被第二次点击替换掉的导航，以及 `#fragment` 导航，WebView 也会调用 `onPageFinished`。页面仍在加载时，这样的调用会被当作它的完成，因此 `webPageDidFinish` 可能提前触发。

WebView also calls `onPageFinished` for a cancelled main-frame navigation (`shouldOverrideUrlLoading` returned true, or a second tap replaced the first) and for a `#fragment` navigation. While a page is still loading, such a call counts as its finish, so `webPageDidFinish` can come early.

SSL 部分依据 Android 模拟器（API 37，2026-12-23）上的测量：页面自身的证书失败后，`onPageFinished` 带的正是失败地址（9/9）；图片证书错误时带的是页面自己的地址。按现在写法的这些代码已于 2026-12-24 在 Android 模拟器（API 37，非真机）上运行（提交 `4fc035f`）：`location.href` 5/5、点击链接 5/5、页面仍在加载时 5/5、重复失败 10/10、含一张坏证书图片的正常页面 5/5、坏图片之后再访问失败地址 3/3。

服务器接受连接却一直不应答时，不会有失败回调，也不会有开始回调：需要时限的应用应自行设置定时器。此结果于 2026-12-25 在 Android 模拟器（非真机）上用 Flutter（`webview_flutter`）运行（提交 `1493bd5`），观察了 10 分钟；原生 Android 视图未运行这一场景。

The SSL lines rest on a measurement on an Android emulator (API 37, 2026-12-23): after a certificate failure of the page itself `onPageFinished` came with exactly the failing address (9 of 9), and for an image with a bad certificate with the page's own address. These lines as written were run on 2026-12-24 on an Android emulator (API 37, not a device) at `4fc035f`: `location.href` 5 of 5, a link tap 5 of 5, a page still loading 5 of 5, a repeated failure 10 of 10, a good page with one bad image 5 of 5, a bad image and then a failing address 3 of 3.

A server that accepts the connection and never answers gives no failure and no start: an app that needs a limit sets its own timer. This was run on 2026-12-25 at `1493bd5` with Flutter (`webview_flutter`) on an Android emulator (not a device), watched for 10 minutes; the plain Android view was not run for this case.
