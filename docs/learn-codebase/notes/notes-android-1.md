> **Not reviewed.** AI-generated notes on commit 9dc7539, read 2026-12-16; unverified unless marked reproduced.

# Android
Labels: **reproduced** = I ran it this session; **read only** = read in code, not run; **unverified** = not run, not on a device.

`Android/core` is pure Kotlin/JVM (no Android types). `Android/binding` feeds it from real callbacks (minSdk 21, compileSdk 34, androidx.fragment 1.8.5; RecyclerView is compileOnly). Kotlin plugin 2.4.0 and AGP 8.13.0 (`Android/build.gradle.kts:1-5`); wrapper Gradle 8.14.3; compiled for Kotlin 2.0 with stdlib 2.0.21 so that consumers on Kotlin 2.0.x can use it (read only). `settings.gradle.kts` includes `:binding` and `:example` only when an SDK is configured (ANDROID_HOME / ANDROID_SDK_ROOT or `sdk.dir` in local.properties); without one `:core:test` still runs. Repositories: Google's mirror of Maven Central is asked first, then mavenCentral (shared CI runners get HTTP 429 from Maven Central).

## Publishing and versions (read only)
- `core/build.gradle.kts:6-7` and `binding/build.gradle.kts:9-10`: `group = -PmavenGroup ?: com.github.ChenYilong`, `version = $VERSION ?: "1.4.0"`. A build from this checkout without `VERSION` makes **1.4.0** artifacts, although 1.5.0 is the published release. Maven Central uses `-PmavenGroup=io.github.chenyilong`; JitPack keeps the default group and passes the commit or tag in `VERSION`.
- Artifact ids: `cyl-dealloc-block-executor-core` (JVM) and `cyl-dealloc-block-executor-android` (AAR, `api(project(":core"))`, `api(androidx.fragment)`).
- New `Android/central-publishing.gradle.kts` (applied by both modules): POM metadata (MIT, SCM, developer), sources and javadoc jars, a local `staging` repository under the root `build/central-staging`, and PGP signing only when `signingInMemoryKey` is given (`ORG_GRADLE_PROJECT_signingInMemoryKey` / `...KeyPassword`). `scripts/publish-platforms.sh` (outside this area) zips and uploads it.
- Debug manifest of `:binding` and the example manifest set `allowBackup=false`, `usesCleartextTraffic=false`.

## Core
- `LifecycleRegistry.of(owner)` keys owners by **identity** (`identityHashCode` buckets), so equal data-class owners get separate registries. Dead buckets are purged on each `of()` call. Locked internally; blocks run outside the lock.
- `LifecycleLog.describer` can be replaced to name owners. **Removed in this range:** the public objects `AnimationEvents` and `BadgeEvents` (custom event name constants) are gone from `LifecycleLog.kt` (git diff f935876..HEAD). Code that imported them no longer compiles; custom names are now documented as `<owner>.<moment>` (`LifecycleRegistry.kt` doc of `addCustomCallback`). read only.
- `LifecycleInfo` adds `previousNightMode`, `previousFontScale`, `previousInsets`, `trimLevel` and now **`webPage`**; its constructor has `@JvmOverloads` (`Types.kt:66`) so the 1.5.0 Java call shapes keep working (test `lifecycleInfoKeepsTheConstructorOfRelease150`).
- `LifecycleEvent` appended (names stay stable): `appDidBecomeActiveOnScreen`, `didTouchOutside` (marked UNVERIFIED on a device in the source), and the web page events `webPageDidStart`, `webPageDidCommit`, `webPageDidFinish`, `webPageDidFail`, `webPageDidLeave`. Android has the web page events first; other platforms follow.
- **Weak objects (new):** `registry.setWeakObject(key, target)` / `weakObject<T>(key)` (`LifecycleRegistry.kt`), and `WeakObjectContainer<T>` (`WeakObjectContainer.kt`). `target` is null once collected **or** once the owner's teardown ran (`LifecycleRegistry.isTornDown`, set at the end of `runDealloc()`, which also clears the weak map).
- `runDealloc()` first calls `LifecycleCenter.endScrollingAtTeardown(owner)`: an owner torn down while dragging gives global observers a `scrollDidEndScrolling`, so `whileUserScrolls` pauses are always resumed. A teardown block can no longer be cancelled once teardown started (class doc).

## Controller mapping
| Event | Controller method | Real source (binding) |
|---|---|---|
| willMoveToParent / didMoveToParent | attach(), destroy() | onFragmentAttached; Activity attaches in create() |
| viewDidLoad | create() | onActivityCreated, onFragmentViewCreated |
| viewWillAppear | start() | onStart |
| viewIsAppearing | resume() | onResume |
| viewDidAppear, then didEnterScreen | resumedAndDrawn() | Activity: pre-draw then post; Fragment: view.post |
| viewWillDisappear | pause() | onPause |
| viewDidDisappear, then didLeaveScreen | stop() | onStop |
| viewDidLayoutSubviews, safe-area insets | layout(), insetsChanged() | decor global-layout listener (Activities, while started) |
| viewWillTransition, traitCollectionDidChange | configurationChanged() | ComponentCallbacks2 (delivered to Activities) |
| didReceiveMemoryWarning | trimMemory(level) | onTrimMemory at RUNNING_CRITICAL or higher except UI_HIDDEN; onLowMemory |
| appDidBecomeActiveOnScreen | appBecameActive() | first onActivityStarted after the app was fully in the background, reported from a posted callback after onResume, for the Activity and its resumed, visible fragments |
| didTouchOutside | touchedOutside() | `observeTouchOutside` (window callback wrapper, ACTION_DOWN) |

- Unlike iOS, returning from the background fires the appear events again.
- No source: viewWillLayoutSubviews, viewLayoutMarginsDidChange.
- Configuration is read from the delivered `newConfig`, because the activity's resources are still stale in that callback (found on a device [code comment]).
- Insets are read from `rootWindowInsets` (API 23+) without installing an insets listener. `insetsProvider` is replaceable in tests.
- **Changed appear/disappear rules (`LifecycleController.kt:75-130`, read only; core suite passes, reproduced):** `pause()` sets `paused`; `resumedAndDrawn()` sends `viewDidAppear` but **not** `didEnterScreen` for a paused owner. `stop()` first sends a pending `viewDidAppear` (via `resumedAndDrawn()`) and then `viewDidDisappear`; with no pause a pending appearance is cancelled with `viewWillDisappear` + `viewDidDisappear` and no appear or screen events. `destroy()` (line 191) also calls `screenVisible(false)`, so a destroyed owner still gets `didLeaveScreen`.
- `appDidBecomeActiveOnScreen`: fires at once when the owner is on screen, else with the next `didEnterScreen`; dropped by `pause()`. The binding counts started activities in static fields (`AndroidBinding.kt:36-38, 206, 247-249`); a configuration change does not count as going to the background.

## Setup and helpers
- Call `AndroidBinding.install(application)` once in `Application.onCreate` (idempotent for the same application).
- `observeWindow(owner, view)`, `observeVisibility(owner, view)`: now **replace** an earlier observation of the same owner and view (removers kept as a tag of the view, ids `cyl_window_observations` / `cyl_visibility_observations` in `res/values/ids.xml`), so listeners no longer stack. read only.
- `observeScrolling(owner, recyclerView)` maps DRAGGING / SETTLING / IDLE and returns a stop function; `observeScrolling(owner, view, idleDelayMillis = 150)` is for other scroll containers (the first scroll change begins, 150 ms of quiet ends with `willDecelerate = false`; the view must already be attached).
- `observeTouchOutside(owner, view, window)`: wraps `window.callback` once (a `Window.Callback by original`), and on ACTION_DOWN reports `touchedOutside()` to every watcher whose view is shown in that window and does not contain the raw touch point. Events pass on unchanged. UNVERIFIED on a device.

## Web pages (new, `WebPage.kt` in core, `WebViewPages.kt` in binding)
- Core, no Android type: `WebPageController(host)` is a state machine; each load is a `WebPage` (owner object with its own registry, `index`, `url`, `isReload`, `isStarted/isCommitted/isFinished`, `error: WebPageError`, `leaveReason: WebPageLeaveReason` = navigation | reload | destroyed). Index 0 is the blank page before the first load: it never starts and is left without `webPageDidLeave`.
- Calls: `pageStarted(url)` (leaves the page before: reason reload when the url equals the previous page's url), `pageCommitted`, `pageFinished`, `pageFailed(url, code, description, isMainFrame)`, `historyUpdated(url, isReload)` (no event, page not left), `destroy()`. Each event fires beforeSuper then afterSuper with `info.webPage`; blocks on the page, on the host registry (every page) or on `LifecycleCenter`.
- Rules: finish and commit once per page; no finish or commit after a failure; a failure with no open load starts a page first (an "inferred" page); a start right after that for the same url adopts the inferred page (`adoptNext`, cleared by any other call); a leave from inside a leave block, or a destroy inside a leave block, leaves the page only once.
- Scopes: every page has `document` (`WebPageScope`), plus named scopes (`scope(name)`, `endScope(name)`). Order on leave: named scopes in opening order, `document`, then the page's teardown blocks. `addCleanup(key?, block)` replaces by key; on an ended scope it runs at once and returns 0.
- Binding: `AndroidBinding.observeWebView(webView, owner = null): WebViewPageBinding` (one per web view, `WeakHashMap`). **It never sets a `WebViewClient`**: the app forwards `onPageStarted`, `onPageCommitVisible` (optional, API 23; without it no `webPageDidCommit`), `onPageFinished`, `onReceivedError`, `doUpdateVisitedHistory` (optional) to the binding, and calls `onDestroy()` before `WebView.destroy()`, or passes the Activity/Fragment as `owner` so teardown calls it (key `cyl.webview.<n>`; `install` runs an activity's teardown during `super.onDestroy()`). `onReceivedError(request, error)` is `@RequiresApi(23)`; on API 21-22 use the overload with plain values (`isForMainFrame = true`).
- Tests: `WebPageControllerTest` 23 and `WebViewPagesTest` 4 (Robolectric, not run).

## Teardown
`destroy()` (`LifecycleController.kt:191`): sets `destroyed`, flushes the pending did events (`resumedAndDrawn()`, `stop()`), `screenVisible(false)`, fires the move events, then `runDealloc()`. The binding then drops the controller.

## Example app (read only)
`Android/example`: `MainActivity` now sets its theme back to Material Light in `onCreate` (the manifest gives it a launch theme `cyl_LaunchTheme`, with `values-v31/cyl_styles.xml` for the Android 12 splash) and calls `observeTouchOutside(this, firstChild, window)`. New launcher icons (`mipmap-*/cyl_ic_launcher.png`), splash drawables and a launch picture (about 490 KB PNG). Other screens: List, Scroll, NestedScroll, Second. The example covers device checks; see notes-examples-1.md.

## Verification (this session)
- **Reproduced:** `./gradlew --offline :core:test` on a scratch copy of `Android/` with JDK 17.0.21 (Gradle's cached toolchain), ANDROID_HOME unset: BUILD SUCCESSFUL, 78 tests passed, 0 failed (equals the sum of `@Test` in core: 15+17+15+2+6+23). Gradle needed write access to its user cache, which the sandbox denied; the run used the unsandboxed retry.
- **Reproduced:** the Android Studio JBR on this Mac is **JDK 25.0.4**, and the wrapper Gradle 8.14.3 fails on it with the bare message "25.0.4" (no Gradle supports it). The `gradle.sh` comment "the Android Studio JBR is 21" is out of date; set `JAVA_HOME` to a JDK 17 to 21 first (`gradle.sh` keeps an existing JAVA_HOME, even a JDK 11 one, which also fails).
- **Not run:** `:binding` tests (Robolectric, needs the Android SDK and the android-all jar), the example app, publishing, any device.

## Risks (details in notes-findings-1.md)
- Fixed since the first notes (read only, core suite green): stacked `observeWindow` / `observeVisibility` listeners; `viewDidAppear` arriving after `viewDidDisappear`; `didEnterScreen` after a quick pause.
- Still true: because of the static registry map, blocks must use the owner parameter and not capture the owner.
- New: `observeTouchOutside` marks a window as wrapped before checking that its callback exists (`AndroidBinding.kt:135-136`); and a callback the app installs later replaces the wrapper for good. Both read only.

## Build helpers
`Android/scripts/gradle.sh` now runs the project wrapper (Gradle 8.14.3; Gradle 9.6+ cannot apply AGP 8.13): it keeps an existing `JAVA_HOME`, else looks for `/usr/lib/jvm/java-17-*`, `temurin-17-*`, then the Android Studio JBR (see the JDK 25 problem above). `test-mirror.sh` is macOS-specific (copy to an APFS folder because the source volume is exFAT).
