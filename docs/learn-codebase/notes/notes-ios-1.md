> **Not reviewed.** AI-generated notes on commit 9dc7539, read 2026-12-16; unverified unless marked reproduced.

# iOS (reference implementation)
Swift, iOS 15+, version 1.5.2 (podspec, `CYLDeallocBlockExecutor.podspec`; newest git tag 1.5.2) [read]. CocoaPods (podspec), SwiftPM (`Package.swift`, tools 5.9, Swift 5 language mode, iOS 15, no dependencies) and Carthage (shared scheme `CYLDeallocBlockExecutor-Framework` of `CYLDeallocBlockExecutor.xcodeproj`). There is **no `Cartfile` in the repository** (`git ls-files`): a consumer writes their own. Sources: 8 Swift files, 3,706 lines with the tests and the Example, in `CYLDeallocBlockExecutor/`. Changed since f935876: podspec version 1.4.0 to 1.5.2; `CYLDeallocExecutor`, `CYLLifecycle`, `CYLLifecycleCenter`, `CYLLifecycleLog`, `CYLLifecycleSources`, `NSObject+CYLDeallocBlockExecutor`. `CYLCallbackModel.swift` and `UIViewController+CYLLifecycleHooks.swift` are unchanged, so their line references below still hold [read].

## Files
| File | Role |
|---|---|
| NSObject+CYLDeallocBlockExecutor.swift | Public dealloc API, 1.3.0 deprecated shims, legacy `cyl_executeAtDealloc`, and the Objective-C entry points with the 1.3.0 selectors (`:138-160`) |
| CYLDeallocExecutor.swift | Object that runs a closure in `deinit` (used by the legacy API) |
| CYLCallbackModel.swift | Per-object storage: dealloc blocks, lifecycle entries, keys, manual points, forwards |
| CYLLifecycle.swift | Events, timings, info, public lifecycle / custom / forwarding API |
| UIViewController+CYLLifecycleHooks.swift | Replaces UIViewController method implementations |
| CYLLifecycleSources.swift | Window hooks, visibility, scroll observer, app-became-active, touch-outside hook |
| CYLLifecycleCenter.swift | Global observers, dealloc observers, isUserScrolling |
| CYLLifecycleLog.swift | Debug log only. `CYLAnimationEvent` and `CYLBadgeEvent` were deleted in commit 5ae99f8, first released in 1.4.0 (`git tag --contains`) [read] |

## Storage and locking
- `cylDeallocCallbackLock` (recursive, `CYLCallbackModel.swift:15`) guards model creation and identifier allocation (`:323-329`).
- The model has its own `NSLock`; blocks always run outside it, so a block can add or cancel blocks.
- The model holds the owner `Unmanaged` (unretained). Dealloc callbacks receive `Unmanaged<AnyObject>`: do not store it or let it escape.
- Model `deinit` (`:65-73`): walks the dealloc identifiers in sorted order, looks each block up again, then calls `CYLLifecycleCenter.dispatchDealloc`.

## Automatic view-controller hooks
- Installed once, on the first lifecycle block or global observer for a view-controller event. Dealloc-only users pay nothing.
- `method_setImplementation` / `class_addMethod` with the previous IMP captured and called, not selector exchange, so other swizzles keep working (`UIViewController+CYLLifecycleHooks.swift:93-150`). Tests run an exchange-style swizzle both before and after the hooks.
- `end` fires automatically only when the instance's class does not override the method (`:29-32, :67-69`). DEBUG builds print a warning if an `end` block is added to a class that overrides it.
- `traitCollectionDidChange` and `viewIsAppearing` selectors are reached by name. `viewIsAppearing` never fires where UIKit lacks it.
- After `viewDidAppear` / `viewDidDisappear` the hooks fire `didEnterScreen` / `didLeaveScreen`; on appear they also observe the content scroll view (`contentScrollView(for: .top)`, else the first scroll view found).

## Derived sources (installed on demand)
- **Window moves:** hooks on `UIView.willMove(toWindow:)` and `didMoveToWindow`. The fast path for an uninterested view is one associated-object read.
- **Visibility** (`CYLVisibilityState`): in a window, no hidden or alpha ≤ 0 ancestor, frame intersects the window and each enclosing scroll view. Re-evaluated on window moves, KVO of `isHidden` / `alpha`, and the nearest scroll view's `contentOffset`. Fires on changes only.
- **System bars:** views inside UITabBar, UINavigationBar or UIToolbar get no `isHidden` / `alpha` KVO (it would swap their class). Call `view.cylRefreshScreenState()` after changing them.
- **Scrolling** (`CYLScrollObserver`, `CYLLifecycleSources.swift:383-492`): never touches `UIScrollView.delegate`. Drag comes from a pan-gesture target; `willDecelerate` is read by a zero-delay timer on the next run-loop pass; a 60 Hz timer in `.common` mode polls `isDecelerating` for the end.
  - Subscribers are weak. Each runs its own blocks (fired as forwarded); the global observers hear the moment **once**, with the scroll view as owner.
  - Any other scroll view: `owner.cylObserveScrolling(of:)`.
  - A global scroll observer added late attaches to the scroll views already on screen (`:81-98`).
- **appDidBecomeActiveOnScreen:** one notification observer (name spelled as a string so app extensions compile); fires once per activation for on-screen owners with a block, plus visible view controllers when a global observer waits.

## Public API outline
- Dealloc: `cylWillDealloc(selfCallback:)`, `cylWillDealloc(callback:)`, `cylWillDealloc(key:callback:)`, `cylCancelDeallocCallback(identifier: / key:)`, `cylCancelAllDeallocCallbacks()`.
- Lifecycle: `cylAddLifecycleCallback(for:timing:invokeOnce:key:callback:)` with a typed owner, `cylAddLifecycleCallback(forCustomEvent:...)`, cancel / cancel-all / re-arm.
- Dispatch: `cylSetManualLifecycleDispatch`, `cylPerformLifecycle`, `cylInvokeLifecycleCallbacks` (asserts in DEBUG when a view controller's point was not declared manual and no perform is running).
- Custom and forwarding: `cylPostLifecycleEvent`, `cylForwardLifecycleEvents(_:to:)`.

## New since f935876 (all read in code; the tests below cover them but were not run here)
- **`didTouchOutside`** (`CYLLifecycle.swift:61, :90`; `info.touchedView`, `:156`). Views only: `eventAdded` adds a view to the weak `touchOwners` table and installs the hook (`CYLLifecycleSources.swift:49-53`). The hook wraps `UIWindow.sendEvent(_:)` (`:215-233`), calls the previous implementation first, then looks for the first `.began` touch; no gesture recognizer. A view hears a touch that began in **its own window** on a view that is neither itself nor a descendant; `touchedView` is nil when the touch hit no view (`dispatchTouchBegan`, `:238-244`). Finger touches only; a pointer or trackpad scroll is not a touch (doc comment, `CYLLifecycle.swift:59-60`). The hook is installed once and never removed (`touchHookInstalled`, `:207`). The unit test calls `dispatchTouchBegan` directly, because XCTest cannot create a `UITouch`, so the real `sendEvent` wrapper is [unverified].
- **Scroll interruption.** A scroll view that leaves its window while dragged or decelerating used to get no `scrollDidEndScrolling`, so a global pause never got its resume. Now the `willMove(toWindow: nil)` wrapper calls `existingScrollObserver(of:)?.interrupted()` (`CYLLifecycleSources.swift:265-267, :538-549`); `scrolling` makes the end exactly once (`:442, :551-555`); `notifyDepth` / `interruptPending` defer the end when a block of the moment being delivered removed the scroll view (`:442-446, :566-574`). The scroll observer now installs the window hooks (`:328`). This corrects the older gotcha "released while decelerating, no end": the window-leave case is now covered; a scroll view released **without** leaving its window first is still [read] unchanged.
- **Global observers cancelled during a dispatch** do not run in that dispatch: `isRegistered` is checked per entry (`CYLLifecycleCenter.swift:158-159, :169-172`), as on the ports.
- **Objective-C API of 1.3.0 restored** (`NSObject+CYLDeallocBlockExecutor.swift`): `-cyl_willDeallocWithSelfCallback:` (nil block returns 0), `-cyl_executeAtDealloc:` (nil ignored), `-cyl_cancelDeallocCallbackWithIdentifier:`, `-cyl_cancelAllDeallocCallbacks`, `CYLDeallocExecutor -initWithBlock:` (accepts nil), and the constant `CYLDeallocCallbackIllegalIdentifier` as an enum case of `CYLDeallocCallbackLegacyConstant` (`:33-35`; Swift-obsoleted). **Reproduced:** `swiftc -typecheck` of the 8 files for the iOS Simulator SDK (arm64, iOS 15 target) emitted the generated header with exactly those selectors (header lines 371-398), and `Tests/LifecycleTests/CYLObjCCompatTests.m` compiled against it with `-Wall -Werror`, no diagnostics. Only the **dealloc** API has Objective-C names: the lifecycle API is Swift-only (the only `@objc` annotations are in `CYLDeallocExecutor.swift`, `CYLLifecycleSources.swift` (2, internal) and `NSObject+...swift` (6)) [read].
- `CYLDeallocExecutorBlock` and `CYLDeallocSelfCallback` are **still public typealiases** (`CYLDeallocExecutor.swift:10`, `NSObject+CYLDeallocBlockExecutor.swift:17`), as is `CYLDeallocCallback` (`:21`) [read].
- Doc comments no longer name CYLTabBarController or the badge events: custom events are `<owner>.<moment>`, whoever posts a name documents it.

## Gotchas
- A block stored on an object that captures that object is a retain cycle: use the `owner` parameter.
- Derived events fire at `afterSuper` only, `willMoveToWindow` included (it fires before the original method).
- The sources are main-thread only.
- A scroll view released while decelerating **without leaving its window first** takes its observer with it and sends no `scrollDidEndScrolling` [read]; leaving the window now sends it (see above).
- `refreshFlags` (`CYLLifecycleCenter.swift:39-43`) does not count `appDidBecomeActiveOnScreen` as a view event; that event has its own install path.

## Demos
`Example/` (sources) is built by `.examples/CYLDeallocBlockExecutor-Example.xcodeproj` (a hidden folder so that Carthage does not resolve its packages; README line 93) [read]. That project refers to the library through the symlink `.example-packages/CYLDeallocBlockExecutor-Swift -> ..` and takes CYLTabBarController-Swift (`upToNextMajor` from 1.100.6) and CollectionViewClassifyMenu-Swift (from 1.0.1) through SwiftPM (`project.pbxproj:481-501`). `.examples/CYLTabBarControllerTestDemo/` is the second demo. See notes-examples-1.md.

## Tests
`Tests/LifecycleTests/main.swift` (874 lines, 87 `check()` call sites) plus `CYLObjCCompatTests.m` (9 Objective-C checks) form a plain simulator app that prints `RESULT: PASS`. Run: `bash Tests/run-lifecycle-tests.sh <UDID>`, also with `CYL_TEST_CONFIGURATION=release`; the script runs the app twice (second with `-exchangeFirst`). Details in notes-tests-1.md. **Not run here** (no simulator): the last recorded figure in the task log is older than these tests and is not repeated.
