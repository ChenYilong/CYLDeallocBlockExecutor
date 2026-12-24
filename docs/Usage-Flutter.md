# Flutter usage / Flutter 使用详解

中英文对照：每段先中文，后英文。代码只写一份。
Chinese first, English second, in every pair. Code is written once.

Reference / 参考: [Cross-Platform-API.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/Cross-Platform-API.md) (every row and its test / 每一行及其测试), [Lifecycle-Callbacks.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/Lifecycle-Callbacks.md) (iOS design / iOS 设计).

## Install / 安装

| 中文 | English |
|:--|:--|
| 1.5.0 起包 `cyl_dealloc_block_executor` 已发布到 pub.dev，用版本号依赖；源码仍在仓库的 `Flutter/` 目录，也可用 git 依赖。 | Since 1.5.0 the package `cyl_dealloc_block_executor` is on pub.dev: depend on the version; the source stays in the repository's `Flutter/` folder and a git dependency still works. |

```yaml
dependencies:
  cyl_dealloc_block_executor: ^1.6.0
  # or from git:
  # cyl_dealloc_block_executor:
  #   git:
  #     url: https://github.com/ChenYilong/CYLDeallocBlockExecutor.git
  #     path: Flutter
  #     ref: master # or a commit SHA, to pin
```

## Basic use / 基本用法

| 中文 | English |
|:--|:--|
| 给 `State` 加上 `CYLLifecycleMixin`，事件就自动触发：`initState` / `activate` / `deactivate`、`RouteAware`（出现与消失，需提供 `lifecycleRouteObserver`）、`WidgetsBindingObserver`（尺寸、安全区、亮暗、文字缩放、内存压力）。`dispose` 时运行销毁块，是确定的。 | Add `CYLLifecycleMixin` to a `State` and the events fire by themselves: `initState` / `activate` / `deactivate`, `RouteAware` (appear and disappear; provide `lifecycleRouteObserver`), `WidgetsBindingObserver` (size, safe area, brightness, text scale, memory pressure). Teardown blocks run in `dispose`, deterministically. |
| 限制：Dart 无法判断子类是否重写方法，所以 `end` 时机只能手动派发；页面内的 Tab 切换（`IndexedStack`）不会触发出现事件；`viewLayoutMarginsDidChange` 为 N/A。 | Limits: Dart cannot tell whether a subclass overrides a method, so the `end` timing is manual only; a tab switch inside one route (`IndexedStack`) fires no appear event; `viewLayoutMarginsDidChange` is N/A. |

```dart
class _PageState extends State<Page> with CYLLifecycleMixin<Page> {
  @override
  RouteObserver<ModalRoute<dynamic>>? get lifecycleRouteObserver => routeObserver;

  @override
  void initState() {
    super.initState();
    lifecycle.addLifecycleCallback<_PageState>(
      LifecycleEvent.viewWillAppear,
      (owner, id, info) { /* ... */ },
    );
    lifecycle.addLifecycleCallback<_PageState>(
      LifecycleEvent.traitCollectionDidChange,
      (owner, id, info) => owner.applyTheme(),
      key: 'theme',
    );
    lifecycle.addDeallocCallback<_PageState>((owner, id, info) => themeCenter.remove(owner), key: 'theme');
  }

  @override
  Widget build(BuildContext context) => layoutLifecycle(child: const Placeholder());
}
```

## Web page events (2026-12-17)

The lifecycle of the pages of a web view: every page that loads is its own owner object (`WebPage`), the events `webPageDidStart`, `webPageDidCommit`, `webPageDidFinish`, `webPageDidFail` and `webPageDidLeave` fire with `info.webPage`, and what you registered on `page.document` (or a named `page.scope(name)`) is released when the page is left. The controller holds no web view type: your web view's callbacks call it. `webview_flutter` was run on 2026-12-23 on an emulator, not a device: it passed except for SSL failures, which gave no library event. For a real timeout see below, "A server that accepts the connection and never answers" (run on 2026-12-25). The table of the run is in [Cross-Platform-API.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/Cross-Platform-API.md#web-page-events-2026-12-12). A cleanup must not throw: the cleanups after it do not run. `webPageDidCommit` does not fire with the wiring below: `webview_flutter` has no commit callback. It fires only when you call `pageCommitted()`, for example from `onPageCommitVisible` of `flutter_inappwebview`.

```dart
final pages = WebPageController(host: this); // in the State; one per web view, no web view package is a dependency
LifecycleRegistry.of(this).addLifecycleCallback<State>(LifecycleEvent.webPageDidLeave, (o, id, info) {/* info.webPage */});
// NavigationDelegate(
//   onPageStarted: (url) {
//     sslFailed.clear();
//     pages.pageStarted(url);
//   },
//   onPageFinished: (url) {
//     if (sslFailed.remove(url)) {
//       // An SSL failure of the page itself never sends a start: report one, then the failure.
//       pages.pageStarted(url);
//       pages.pageFailed(url: url, description: 'SSL error');
//     }
//     pages.pageFinished(url);
//   },
//   onWebResourceError: (e) => pages.pageFailed(url: e.url, errorCode: e.errorCode, description: e.description, isMainFrame: e.isForMainFrame ?? true),
//   onUrlChange: (c) {
//     // iOS changes the URL before onPageStarted for loadRequest and goBack: after the page has finished, the change may
//     // belong to the next page. `Platform` is from dart:io.
//     final page = pages.currentPage;
//     if (Platform.isAndroid || !(page.isFinished || page.isFailed)) pages.historyUpdated(c.url);
//   },
//   // On Android, an SSL failure of the page calls neither onPageStarted nor onWebResourceError, only this, then onPageFinished. It also comes for
//   // sub-resources, whose address onPageFinished never has: so only remember it here. `sslFailed` is a field: `final sslFailed = <String>{};`.
//   onSslAuthError: (error) {
//     error.cancel();
//     final platform = error.platform;
//     // Android gives the failing address; on iOS there is none (see below).
//     if (platform is AndroidSslAuthError) sslFailed.add(platform.url);
//   },
// );
// dispose() { pages.destroy(); super.dispose(); }
pages.currentPage.document.addCleanup(() => bridge.unregister()); // runs when the page is left
```

On Android, WebView also calls `onPageFinished` for a cancelled main-frame navigation (`NavigationDecision.prevent`, or a second tap replaced the first) and for a `#fragment` navigation. While a page is still loading, such a call counts as its finish, so `webPageDidFinish` can come early.

The SSL lines above were run as written on 2026-12-24 on an Android emulator (API 37, not a device) at `4fc035f`: `location.href` 5 of 5, a repeated failure 5 of 5, a good page with one bad image 5 of 5. A link tap (a real `adb` tap) passed 10 of 10 on 2026-12-25 at `1493bd5`, on an Android emulator. `AndroidSslAuthError` comes from `webview_flutter_android`.

A server that accepts the connection and never answers gives no failure and no start: an app that needs a limit sets its own timer. Run on 2026-12-25 at `1493bd5` with Flutter on an Android emulator (not a device), watched for 10 minutes; the plain Android view was not run for this case.

服务器接受连接却一直不应答时，不会有失败回调，也不会有开始回调：需要时限的应用应自行设置定时器。此结果于 2026-12-25 在 Android 模拟器（非真机）上用 Flutter 运行（提交 `1493bd5`），观察了 10 分钟；原生 Android 视图未运行这一场景。

On iOS (run on an iOS 26.5 simulator, not a device, on 2026-12-24 with `webview_flutter` 4.14.1, 3 times each):

- With `onUrlChange` always forwarded, `loadRequest` and `goBack` after a finished page were reported as a reload with the new address. With the lines above they are a navigation.
- After `pushState` on a finished page the address stays old, and a later `reload()` is reported as a navigation. A fragment change is expected to do the same (not run).
- A certificate failure does send `onPageStarted`, then `onWebResourceError` (-999), so `webPageDidFail` fires. On iOS 26, `onUrlChange` has by then set the page's address back to that of the page before; `error.url` has the failing one, so use `error.url` for a retry. Loading the failed address again is therefore reported as a navigation, and loading the page before again as a reload. A refused connection or a DNS failure does the same (macOS WKWebView probe and the plugin source, not run on iOS).
- `loadRequest` or `goBack` while the page before is still loading is still reported as a reload with the new address (from a macOS WKWebView probe and the plugin source, not run on iOS).
