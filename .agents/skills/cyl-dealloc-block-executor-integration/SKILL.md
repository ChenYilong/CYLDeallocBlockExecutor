---
name: cyl-dealloc-block-executor-integration
description: "Integrate CYLDeallocBlockExecutor (dealloc blocks, UIViewController lifecycle blocks, screen and scroll events, custom events) into an app or library on iOS, Android, Flutter, React Native, HarmonyOS or a WeChat Mini Program. Use whenever a task says replace dealloc, remove an observer when an object dies, run code on viewWillAppear or didEnterScreen without overriding it, or depend on this library the way CYLTabBarController, CollectionViewClassifyMenu, CYLTableViewPlaceHolder or CYLSearchViewController do."
---

# Integrating CYLDeallocBlockExecutor

Re-read on 2026-12-16 at commit `9dc7539` (a learn-codebase run: code read and some tests run, no device; see `docs/learn-codebase/notes/CHANGES.md`). Written for third parties (an app, or a library of your own). Install it as a Claude Code plugin from the mirror (`claude plugin marketplace add ChenYilong/CYLDeallocBlockExecutor-Swift#<tag>`, then `claude plugin install cyldeallocblockexecutor-skills@cyldeallocblockexecutor`) or copy this folder from the same tag. **Pin a tag that has `.claude-plugin/`:** tags up to 1.5.2 have the skills folder but no plugin manifest (checked with `git cat-file` on 2026-12-16); the first tag made after the manifests were added has both. Source of truth, in this order: the code, `docs/`, then `README.md` of
<https://github.com/ChenYilong/CYLDeallocBlockExecutor>. Written on 2026-12-12 against `master` of this library (tag 1.5.2) and the four sister projects at these commits: CYLTabBarController `e11f6a0`,
CollectionViewClassifyMenu `c8e913f`, CYLTableViewPlaceHolder `d153254`, CYLSearchViewController `1732df5`. Code changes: check a name in
the code before you rely on it. Links to this library's documents are absolute, because this folder is copied into your project.

## 1. Decide before you write code

1. **Which platform?** The concept is the same everywhere: add a block to an object; the block receives `owner` and its own identifier;
   several blocks per event; cancel by identifier or key; the same key replaces the earlier block. Only the install and the host
   wiring differ (section 3).
2. **Only dealloc, or lifecycle too?** `cylWillDealloc` needs nothing else. Lifecycle events on a `UIViewController` need no override.
3. **iOS: one URL per dependency graph.** Never put the main repository and the mirror in one graph (SwiftPM sees two packages
   with one product). With CYLTabBarController or CYLSearchViewController in the graph, use the mirror. See section 2.

## 2. iOS (Swift, iOS 15 and later)

### Install

| You are | Use | Why |
| :-- | :-- | :-- |
| A library, or an app whose graph also contains CYLTabBarController or CYLSearchViewController | `https://github.com/ChenYilong/CYLDeallocBlockExecutor-Swift.git`, `from: "1.6.0"` (`scripts/release.sh bump` keeps this version equal to the newest release; 1.5.3 is the first tag whose mirror ships these skills and `.claude-plugin/`, and an older `from:` such as `"1.4.0"` also resolves, to the newest 1.x) | Owner's decision ([README](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/README.md), "SwiftPM", and [docs/Release.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/Release.md)): CYLTabBarController and CYLSearchViewController depend on this mirror (read in their `Package.swift`; CYLTableViewPlaceHolder and CollectionViewClassifyMenu reach it through CYLTabBarController-Swift). It holds `Package.swift`, the sources, `LICENSE` and, since the first release made after the skills were added, these skills (`.agents/skills/`) and the plugin manifests (`.claude-plugin/`) (about 70 KB for both); the sources alone were about 120 KB cold; the main repository is about 40 MB cold, measured 2026-12-02/03). Same files as the tag. One URL in the graph, or SwiftPM sees two packages. |
| A stand-alone app | `https://github.com/ChenYilong/CYLDeallocBlockExecutor.git`, `from: "1.6.0"` | What the README gives; the mirror also works and is cheaper. |

```swift
// Package.swift (mirror)
.package(url: "https://github.com/ChenYilong/CYLDeallocBlockExecutor-Swift.git", from: "1.6.0"),
// target
.product(name: "CYLDeallocBlockExecutor", package: "CYLDeallocBlockExecutor-Swift"),
```

With the main URL the package name in the product line is `CYLDeallocBlockExecutor`. Check the Releases page of the repository for the newest tag before you pin.

- Xcode: File > Add Package Dependencies, choose the product `CYLDeallocBlockExecutor`.
- Swift: `import CYLDeallocBlockExecutor`. Objective-C: `@import Foundation;` then `@import CYLDeallocBlockExecutor;`
  (the 1.3.0 **dealloc** selectors keep their names: `cyl_willDeallocWithSelfCallback:`, `cyl_executeAtDealloc:`, `cyl_cancelDeallocCallbackWithIdentifier:`, `cyl_cancelAllDeallocCallbacks`, `-[CYLDeallocExecutor initWithBlock:]` and the constant `CYLDeallocCallbackIllegalIdentifier`; the old headers are gone; the lifecycle API is Swift only).
- **CocoaPods:** the trunk is read-only since 2026-12-02 and stays at 1.4.0 ([docs/Release.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/Release.md)). Take a later version by git tag:
  `pod 'CYLDeallocBlockExecutor', :git => 'https://github.com/ChenYilong/CYLDeallocBlockExecutor.git', :tag => '1.6.0'`.
  Reported in [docs/SPM-Support.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/SPM-Support.md) (2026-12-05 checks): `pod lib lint` passes for 1.5.2 and an Objective-C app with that `:tag`
  installs, builds and runs on iOS 17.5 (the dealloc block ran). The CollectionViewClassifyMenu Example Podfile uses an unversioned
  `pod`, which only works while the trunk lists a version; do not copy that.
- Carthage: this repository has **no** `Cartfile`; write your own `Cartfile` entry for the repository. The shared scheme is `CYLDeallocBlockExecutor-Framework`; Carthage builds from source.

### The calls, as the four sister projects use them

```swift
// 1. Teardown instead of dealloc. owner is Unmanaged: use it inside the block only, never keep it, never capture a weak self.
object.cylWillDealloc(key: "yourapp.teardown") { owner, _, _ in /* remove observers, clear state */ }

// 2. A keyed lifecycle block (CYLTabBarController: key "cyl.core.viewWillAppear" and others, one block per key).
controller.cylAddLifecycleCallback(for: .viewWillAppear, key: "yourapp.viewWillAppear") { controller, _, info in }

// 3. Run after layout (CYLTabBar uses a keyed .end block; invokeOnce: true runs it a single time).
view.cylAddLifecycleCallback(for: .viewDidLayoutSubviews, timing: .end, invokeOnce: true) { view, _, _ in }

// 4. Screen events on a UIView (CYLSearchViewController's search bar): enter the screen, return to the foreground on screen,
//    a touch outside the view while it is editing.
bar.cylAddLifecycleCallback(for: .didEnterScreen, key: "yourapp.focus") { bar, _, _ in }
bar.cylAddLifecycleCallback(for: .appDidBecomeActiveOnScreen, key: "yourapp.active") { bar, _, _ in }
bar.cylAddLifecycleCallback(for: .didTouchOutside, key: "yourapp.outside") { bar, _, _ in }
_ = bar.cylCancelLifecycleCallback(key: "yourapp.outside")   // when the feature is switched off

// 5. A controller's own contents (CYLSearchController): block on another object, cancelled by key.
contents.cylAddLifecycleCallback(for: .viewDidDisappear, key: "yourapp.leave") { contents, _, _ in }
```

Which project shows which idea (read the file, then copy the idea, not the project's names):

| Project | What it uses this library for | Where to read (repository: path) |
| :-- | :-- | :-- |
| CYLTabBarController | Its core controller adds keyed `viewWillAppear`, `viewDidAppear`, `viewWillDisappear`, `viewDidDisappear` blocks; the tab bar adds a keyed `.end` layout block; the example counts dealloc callbacks through `cylWillDealloc(key:)`; custom events `cyl.badge.*` | CYLTabBarController: `CYLTabBarController/Swift/CYLTabBarController+CYLLifeCycle.swift`, `CYLTabBar+CYLImplementation.swift`, `docs/Lifecycle-Library.md` (in CYLTabBarController) |
| CYLSearchViewController | Focus when the bar appears (`didEnterScreen`, `appDidBecomeActiveOnScreen`), hide the keyboard on `didTouchOutside` (only while editing), leave on the contents' `viewDidDisappear`; each behaviour is a keyed block cancelled when the option is turned off | CYLSearchViewController: `Sources/CYLSearchBar/CYLSearchBarView.swift`, `CYLSearchController.swift` |
| CYLTableViewPlaceHolder | Depends on it through CYLTabBarController-Swift (its `CYLAnimatedItem` engines); tests that one library copy is in the graph. In the code read for this skill, its own placeholder code (`UITableView+CYLTableViewPlaceHolder.swift`) did not call the library | CYLTableViewPlaceHolder: `Package.swift` (regression guard), `Tests/` |
| CollectionViewClassifyMenu | Depends on it through CYLTabBarController's `CYLAnimatedItem` product; its Mini Program, HarmonyOS and Android ports carry the library as a vendored copy or a dependency | CollectionViewClassifyMenu: `Package.swift`, `harmony/cyldeallocblockexecutor/VENDORED.md` |

### Rules that avoid the known bugs

- **Always give a key to a block that belongs to one feature.** The last block added under a key replaces the earlier one, and
  `cylCancelLifecycleCallback(key:)` removes it. A keyed block is **not** removed by cancel-all or re-arm-by-event: whoever holds the key owns it.
- Prefix keys with your own name (`yourapp.…`). Keys and custom event names are global strings. Custom events are written
  `<owner>.<moment>` (for example `cyl.badge.didShow`); the library only routes them, the sender defines them.
- `owner` is `Unmanaged<AnyObject>` in a dealloc block: `owner.takeUnretainedValue()` inside the block only. A `weak self` is already
  `nil` in dealloc. A block that captures its owner strongly keeps it alive.
- A block cannot be cancelled once the object has started to deallocate.
- A scroll view that is not a controller's content scroll view needs `cylObserveScrolling(of:)` to give scroll events.
- A view inside a system bar (a search bar in a navigation bar) gets `didEnterScreen` only when it moves between windows: call
  `cylRefreshScreenState()` when it changes by itself.
- A UIKit override that does not call `super` never reaches the hooks. A class that overrides a method and uses `.end` timing calls
  `cylPerformLifecycle` in the override.
- `CYLDeallocSelfCallback` and `CYLDeallocExecutorBlock` are still public typealiases (`NSObject+CYLDeallocBlockExecutor.swift`, `CYLDeallocExecutor.swift`); new code uses the closure with `owner`, `identifier` and `info` (`cylWillDealloc(callback:)` or the keyed form).
- **`didTouchOutside` is for views.** It fires for a finger touch that began in the view's own window on something that is not the view or one of its descendants (`info.touchedView` can be nil). The library wraps `UIWindow.sendEvent(_:)` once, only while a view has such a block.
- A scroll view that leaves its window mid-scroll still gets `scrollDidEndScrolling`, so a `CYLLifecycleCenter.whileUserScrolls` pause is always resumed. A global observer cancelled by an earlier one in the same dispatch does not run.
- Dealloc and lifecycle blocks of one object share one identifier sequence; in a dealloc block capture what you need beforehand instead of reading the owner's properties (its storage is being torn down).

## 3. Other platforms

All six platforms share the model, the event names and the `owner` / identifier / key rules. Per-platform detail:
[Usage-iOS / Android / Flutter / ReactNative / HarmonyOS / MiniProgram](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/) (`docs/Usage-<Platform>.md`); every function and its test evidence: [Cross-Platform-API.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/Cross-Platform-API.md).

| Platform | Install (from `docs/Usage-<Platform>.md` of this library, master, 1.6.0; if a registry does not list 1.6.0 yet, see that page) | Host wiring you must add |
| :-- | :-- | :-- |
| Android (Kotlin) | Maven Central since 1.5.0 (the folder's Gradle files default to version `1.4.0` unless `VERSION` is set; a checkout build is not the release): `io.github.chenyilong:cyl-dealloc-block-executor-core:1.6.0` and `io.github.chenyilong:cyl-dealloc-block-executor-android:1.6.0` (JitPack `com.github.ChenYilong.CYLDeallocBlockExecutor:…:<tag or commit>` still works; then add `maven("https://jitpack.io")`) | `AndroidBinding.install(application)` once in `Application.onCreate`. The stock binding gives configuration, memory and layout events to Activities only. A block that captures its owner leaks. **Web views:** `AndroidBinding.observeWebView(webView, owner)` never sets a `WebViewClient`; forward `onPageStarted`, `onPageFinished`, `onReceivedError`, optionally `onPageCommitVisible` and `doUpdateVisitedHistory`, and call `onDestroy()` before `WebView.destroy()`. `onReceivedError(request, error)` is API 23+ (use the plain-values overload below that). The custom-event name constants `AnimationEvents` and `BadgeEvents` no longer exist |
| Flutter (Dart) | pub.dev since 1.5.0: `cyl_dealloc_block_executor: ^1.6.0` (a git dependency on the `Flutter/` folder also works, but its `pubspec.yaml` says `1.4.0` and `publish_to: none`: only the pub.dev package is published with the release version) | `with CYLLifecycleMixin<Page>` on the `State`; give the mixin your `RouteObserver` or appear events do not fire; add blocks for `viewDidLoad` and the move events **before** `super.initState()`; `didTouchOutside` needs `touchOutsideLifecycle(child:)` around the page; `appDidBecomeActiveOnScreen` fires on every return to `resumed` while the page is on screen |
| React Native (TypeScript) | `npm install cyl-dealloc-block-executor-react-native@1.6.0` (npm has 1.5.x only under the old name `cyl-dealloc-block-executor`; TypeScript source, `main` is `src/index.ts`; whether Metro compiles it from `node_modules` is not verified in a host app) | `useLifecycle(owner)`, imported from `cyl-dealloc-block-executor-react-native/src/native` (the package index does not export it; `navigationMode: 'stack' | 'immediate'` is an option); spread `scrollHandlers` on the ScrollView or FlatList and `onTouchStart` on the root view (`didTouchOutside`); no safe-area source is supplied, so pass `safeAreaInsets` yourself; the folder's `package.json` says `1.4.0`, `private: true`; appear events need the navigation object; an unstable `navigation` value remounts and runs teardown blocks; Android memory warnings need host forwarding |
| HarmonyOS (ArkTS) | source in `HarmonyOS/`, HAR module in `HarmonyOS/cyldeallocblockexecutor`; its ohpm name is `cyl-dealloc-block-executor` (the folder keeps the old name; the HAR is published by hand, and its build is unverified). `Index.ets`, the ohpm entry, does not export `WeakObjectContainer` or the option types; reach weak objects through `registry.weakObject(key)`. CYLTabBarController keeps a vendored copy with a sync script and a `--check` | Forward `aboutToAppear`, `onPageShow` and the others to the `LifecycleController`; call `applicationDidBecomeActive()` only after a background (not at launch) and `dispatchTouchStart({timestamp})` from a root `onTouch` (`TouchType.Down`); `viewWillTransition` needs a forwarded `onAreaChange`; ArkTS strict rules may reject `any`, `in` and object spread |
| WeChat Mini Program | npm since 1.5.0: `npm install cyl-dealloc-block-executor-miniprogram@1.6.0`, then Tools > Build npm in WeChat DevTools and `require` it (not verified on a real device). **Warning (read, not run):** the publish file list of 1.5.x left out `weak.js`, which `index.js` and `registry.js` require, so a 1.5.x npm package may not load; the list of 1.6.0 includes it | Wrap the page with `withLifecycle`; blocks added in `onLoad` miss the load events; no layout events; component lifetimes are not wrapped |

## 4. Check your integration

1. One copy of the library in the graph: `swift package show-dependencies` (or `xcodebuild -resolvePackageDependencies`) lists
   `CYLDeallocBlockExecutor` once, under one URL.
2. A test that creates the object, adds a keyed teardown block, releases the object, and sees the block run once; a second test that
   cancels the key and sees no run.
3. Create and release the object 100 times: no growth of memory, and the blocks run in order of identifier.
4. Switch the feature off: its keyed blocks are cancelled (`cylCancelLifecycleCallback(key:)` returns `true`).
5. Build with warnings as errors for the iOS Simulator; for an Objective-C consumer, build once with `@import CYLDeallocBlockExecutor;`.
6. Do not claim real-device behaviour: the repository's own evidence is emulator and simulator runs (see
   [Cross-Platform-API.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/Cross-Platform-API.md)).

## 5. If something is missing

The library does not know your component's event names (the event-name constants were removed in 1.4.0); define your own
`<owner>.<moment>` names. If the library lacks an API, report it to the owner of CYLDeallocBlockExecutor rather than reaching into its
internals.