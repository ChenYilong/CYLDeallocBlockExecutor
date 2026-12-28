# Changelog

## Unreleased

- iOS, **behaviour change**: the teardown no longer runs the owner's `-class` to name it for dealloc observers and the log, so an override that reads a destroyed weak variable no longer ends the process. A subclass that something other than KVO made at run time is now named by itself.
- iOS: a cycle of forwards (also an object that forwards to itself) no longer ends the process with a stack overflow; one delivery passes through an object once on each chain.
- Android, Flutter, React Native, HarmonyOS and Mini Program: a cycle of forwards (also an object that forwards to itself) no longer ends with a stack overflow; one delivery passes through a registry once on each chain, as on iOS.
- iOS: scroll subscribers are told apart by identity, so two equal objects both hear the scroll view, also when the `hash` of one changes.
- iOS, **behaviour change**: a view controller now delivers its view controller events (`viewDidAppear` and the others) to its forward targets after `super`, also when it has no block of its own for them or only one at another timing. Manual dispatch of `.afterSuper` switches it off.
- iOS, **behaviour change**: a view with a scroll block no longer hears a scroll view it has left (removed from the window, or moved to another place in it). A drag it saw begin still ends for it. After a move within one window, also when another scroll view is put between, a view hears no scroll view until it enters a window again or gets a new scroll block. A view that was away when a drag began and comes back before it ends hears the end without the beginning. What the app subscribed with `cylObserveScrolling(of:)` stays, also after the view left.
- iOS: a dealloc block, lifecycle block, forward or weak key on an object whose references Core Foundation or libdispatch counts (`Timer`, `NSURL`, `CGImage`, `DispatchQueue` and others) no longer ends the process when that object is released (also in 1.6.0 and 1.6.1). Such an object's own dealloc block must still not use it.
- iOS, **behaviour change**: global `didEnterScreen` and `didLeaveScreen` observers now also hear view controllers without blocks of their own.
- iOS: a view controller with only `didEnterScreen`, `didLeaveScreen` or scroll blocks now hears them, and one that forwards all events delivers the screen events, also when nothing else in the process had installed the view controller hooks.
- iOS: a scroll block on a view that was not yet in a window now hears the drag also when nothing else in the process had installed the window hooks.
- iOS, **behaviour change**: a view with only a dealloc block or a weak key is no longer tracked for screen events (no KVO on it), so a `didEnterScreen` block or forward added while it is on screen runs, also for a view with only a dealloc block (before, it did not run). Against 1.6.0 and 1.6.1, a global `didEnterScreen` or `didLeaveScreen` observer added while such a view is already in a window no longer hears it until its next window move, as for a plain view (`cylRefreshScreenState()`, called after the observer was added, also starts following it).
- Android: `LifecycleRegistry.of` looks only at the registries of its own owner; registries of collected owners are removed through a `ReferenceQueue`. It no longer walks every registry on each call.
- Added on iOS: `CYLWeakObjectContainer<T>` (one object held weakly in a box, `Hashable` by identity; Objective-C uses `initWithTarget:`) and `cylSetWeakObject(_:forKey:)` / `cylWeakObject(forKey:)` on any `NSObject`, as on the other platforms. Inside the dealloc blocks that run while an object is being deallocated both give nothing ([docs/Usage-iOS.md](docs/Usage-iOS.md), "Weak object container"). No existing API changed.
- Android: owners that are equal (`equals`) are no longer treated as one by `AndroidBinding`. Before, two equal data-class owners shared one controller, and observing a view for one removed the other's window or visibility observation. Owners are now compared by identity, as `LifecycleRegistry` does.

## 1.6.1

- iOS: replacing or cancelling a `CYLLifecycleCenter` callback or dealloc observer no longer hangs the main thread for ever when the old block held the last reference to an object that has blocks of this library.
- iOS web page events, **behaviour change**: after a failed page, a failure for another address (or a failure after the failed page's finish) is a page of its own, as on the other platforms. Before, iOS ignored every failure until another page started.
- iOS web view: a load that WebKit fails without starting it (an app-bound domain) no longer marks the page that is committed and still loading as failed; that page keeps its finish. The blocked load is not reported then.
- iOS: replacing or cancelling a dealloc or lifecycle block no longer hangs when an object the old block captured cancels on the same owner in its `deinit`.
- iOS: a block that a `cylWillDealloc` block adds to its own object while that object is being deallocated is now dropped. Before, it stayed behind at that address: a later object there lost its dealloc blocks, and a lifecycle block could run for that later object.
- iOS: what the release of an object captured by a lifecycle block adds during the teardown no longer stays at the address, and a weak forward target that loses its last reference during a forward is no longer released under a lock (a hang).
- The framework that Carthage builds carries the release version (`MARKETING_VERSION`, was 1.3.0), and `scripts/release.sh bump` sets it and the HarmonyOS package version with its lock file, and keeps the file modes.
- Android, Flutter, React Native, HarmonyOS and the Mini Program: no code change since 1.6.0. Their packages of 1.6.1 carry the new version number.
- iOS, known limit: a dealloc or lifecycle block or a forward on a `Timer`, `NSURL`, `DispatchQueue` or another object that Core Foundation or libdispatch counts (many `NSString` and `NSNumber` objects too) ends the process when that object is released. This is also so in 1.6.0, and it is not fixed in 1.6.1. The deprecated `cyl_executeAtDealloc` works on these objects.

## 1.6.0

- iOS web page lifecycle, fixes after a review: `history.back()` / `history.forward()` to another document is `navigation`, not `reload`; a load asked for while a commit is on its way no longer moves the page to its address; `cylObserveWebPages` returns a new binding after `onDestroy()`, keeps one owner at a time and destroys on the main thread; a page started by a `webPageDidLeave` block gets its own leave. The sample of docs/Usage-iOS.md compiles as printed and no longer keeps the view controller alive.
- iOS: after `loadHTMLString` replaced the page at address A, loading A again is reported as `navigation`, not `reload`. This holds once the HTML page has finished loading; while it is still loading, loading A is reported as `reload`. Run with real loads on iOS 27.2 and 17.5 simulators.
- iOS web page lifecycle, fixes after a second review: `cylObserveWebPages(owner: self)` inside the owner's `deinit` no longer aborts; the next owner of a web view gets a living binding (forward to the one the call returns); observing again after `onDestroy()` no longer hangs; an HTML string page no longer takes the next load's address, unless that is the address of the page it replaced (docs/Usage-iOS.md); a redirected commit with a history entry takes the new address; a reload over a fragment while loading is `reload`; an address that is not settled is not reported for the page being left; two blocks of one leave that each start a page no longer recurse.
- iOS: web page lifecycle for `WKWebView` (`CYLWebPageController`, `webView.cylObserveWebPages()`, the five `webPage…` events). The app can forward every `url` change to `historyUpdated`, although WebKit changes it before the load starts. Run with real page loads on a simulator, not on a device.
- Added on Flutter, React Native, HarmonyOS and the Mini Program: the web page lifecycle of Android (`webPageDidStart`, `webPageDidCommit`, `webPageDidFinish`, `webPageDidFail`, `webPageDidLeave`, `info.webPage`, `WebPage`, `WebPageScope`, `WebPageController`). No web view dependency: the app forwards the callbacks of its web view to the controller. Mini Program: `webpage.js` is in the npm file list. The commit event has no platform signal on Flutter, React Native and the Mini Program. Host tests, then real web view runs of 2026-12-23 on emulators and WeChat DevTools, no device: HarmonyOS ArkWeb passes; Android `WebView` and Flutter pass except that an SSL failure gives no library event; the Mini Program is partial; React Native failed with the wiring documented then; use `webViewCallbacks` instead (next entry) ([docs/Cross-Platform-API.md](docs/Cross-Platform-API.md), "Web page events").
- Added on React Native: `webViewCallbacks(() => controller, Platform.OS)`, the `<WebView>` callbacks `onLoadStart`, `onLoadEnd`, `onError` and `onNavigationStateChange` for a `WebPageController` (use all four). Still no web view dependency. `webPageDidCommit` does not fire with them. Run on an Android emulator, not on a device; limits in [docs/Usage-ReactNative.md](docs/Usage-ReactNative.md).
- Added on Android (core) and Flutter: `LifecycleRegistry.markMounted()`, for an owner used again after a teardown (React Native and HarmonyOS had it already). A torn-down target of a forward hears nothing until it is called.
- Android: `observeWebView` on a reused web view returns a live page binding, and the owner before no longer destroys it.
- React Native, HarmonyOS, Mini Program: a torn-down target of a forward hears nothing; on React Native and HarmonyOS until it is mounted again, on the Mini Program for good. React Native and Mini Program without `WeakRef` also release it at its teardown; a `WeakObjectContainer` does so too on React Native, on the Mini Program at its next read.
- Android and Flutter: a torn-down target of a web page's own forward is silent; the forward to the host stays.
- Web page lifecycle on Android, Flutter, React Native, HarmonyOS and the Mini Program (not iOS): a failure for another address after a failed page is reported, as a page of its own; a failure repeated after its load finished is reported again.
- React Native: a remount of a focused screen keeps its appear state. `WebViewLoadEvent.nativeEvent` has `navigationType` (iOS only).
- Mini Program example: it loads again (every library file is copied).
- All platforms: the five `webPage…` events are new cases of `CYLLifecycleEvent` / `LifecycleEvent` (Android: since tag 1.5.3, new for users of Maven 1.5.0). Code that lists every case without a default must add them: a Swift or Dart `switch`, a Kotlin `when` without `else`, and in TypeScript a `Record<LifecycleEvent, …>` or an exhaustive `switch`.
- Android: a page that a `webPageDidLeave` block starts gets its own leave; a page's cleanups also run when a leave block throws; a new `LifecycleController` for a torn-down owner calls `markMounted()`.
- iOS: the teardown blocks of an owner run from an object the owner holds, no longer from the deallocation of the callback store; they still run when the owner is released.
- React Native on HarmonyOS (RNOH): no `WeakRef` needed, and the memory warning comes from RNOH's `memoryWarning` event. Written, never run on RNOH.
- HarmonyOS: a second `LifecycleController` for a torn-down owner hears forwarded events again.

## 1.5.3 (git tag of 2026-12-17; never published to Maven Central, npm or pub.dev, where 1.6.0 carries its changes)

- Android: web page lifecycle. Core: `LifecycleEvent.webPageDidStart`, `webPageDidCommit`, `webPageDidFinish`, `webPageDidFail`, `webPageDidLeave` (appended), `LifecycleInfo.webPage`, `WebPage`, `WebPageScope`, `WebPageError`, `WebPageLeaveReason`, `WebPageController`. Binding: `AndroidBinding.observeWebView(webView, owner)`, `WebViewPageBinding`. Additive for source, except a `when` over every `LifecycleEvent` without `else`; modules that build or copy a `LifecycleInfo` and were compiled against 1.5.0 must be recompiled (the Java constructor of 1.5.0 is kept); the other platforms followed on 2026-12-17; iOS followed on 2026-12-21, with real page loads on a simulator on 2026-12-22 (both in 1.6.0) ([docs/Cross-Platform-API.md](docs/Cross-Platform-API.md), "Web page events").
- Added on Android (core), Flutter, React Native, HarmonyOS and the Mini Program: `WeakObjectContainer` (one object held weakly in a box; no object once it was collected or torn down) and `LifecycleRegistry.setWeakObject` / `weakObject` / `isTornDown`. See [docs/Cross-Platform-API.md](docs/Cross-Platform-API.md), "Weak object container". iOS does not have it yet. No existing API changed.

## Package names (owner's order 2026-12-08, release after 1.5.1)

Package names are uniform across the ChenYilong libraries: the base is the iOS pod name, "cyl" prepended if missing. Registries cannot rename a package, so the new names are published as new packages and the old ones are deprecated. Only names changed; no code changed.

| Registry | Old name | New name |
| :-- | :-- | :-- |
| npm (React Native) | `cyl-dealloc-block-executor` (1.5.0, 1.5.1) | `cyl-dealloc-block-executor-react-native` |
| ohpm (HarmonyOS) | `cyldeallocblockexecutor` (never published) | `cyl-dealloc-block-executor` |

Unchanged: pub.dev `cyl_dealloc_block_executor`, Maven `io.github.chenyilong:cyl-dealloc-block-executor-core` and `-android`, npm `cyl-dealloc-block-executor-miniprogram` and `-harmonyos`.

Migration:

- React Native: `npm uninstall cyl-dealloc-block-executor && npm install cyl-dealloc-block-executor-react-native`, and change every import from `'cyl-dealloc-block-executor'` to `'cyl-dealloc-block-executor-react-native'`. The old package gets `npm deprecate cyl-dealloc-block-executor "Renamed to cyl-dealloc-block-executor-react-native"`.
- HarmonyOS: a project that vendors the module `cyldeallocblockexecutor` changes its `oh-package.json5` dependency key and its `.ets` import specifier from `cyldeallocblockexecutor` to `cyl-dealloc-block-executor`; the module folder and `module.json5` name stay `cyldeallocblockexecutor`.

## 1.5.1, 1.5.0

See the GitHub releases.
