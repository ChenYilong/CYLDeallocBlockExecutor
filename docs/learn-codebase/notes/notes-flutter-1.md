> **Not reviewed.** AI-generated notes on commit 9dc7539, read 2026-12-16; unverified unless marked reproduced.

# Flutter

Labels: **[read]** read in code, not run; **[unverified]** not checked; **[reproduced]** reproduced by running code. Nothing in this file is [reproduced]: no Flutter or Dart SDK was available on the reading machine, so the 56 Dart tests were not run.

Package `cyl_dealloc_block_executor`; `Flutter/pubspec.yaml` says `version: 1.4.0`, `publish_to: none`, Dart >=3.4, Flutter >=3.22 [read]. The pub.dev release is built from a staged copy: `scripts/publish-platforms.sh:124-129` copies `lib`, `pubspec.yaml`, `analysis_options.yaml`, deletes the `publish_to:` line, rewrites `version:` and appends homepage and repository [read]. So the 1.4.0 / `publish_to: none` in the folder is not the published version (docs say 1.5.0 is on pub.dev, `docs/Publishing-Platforms.md:5`). A git dependency on the `Flutter/` folder reads the folder pubspec as it is [read].

## Files (changed since f935876 in bold)
`lib/cyl_dealloc_block_executor.dart` exports `src/`: lifecycle_registry, lifecycle_center, lifecycle_event, lifecycle_mixin, lifecycle_log, **weak_object_container** (line 10). Size: lifecycle_mixin.dart 486 lines, lifecycle_registry.dart 444, lifecycle_center.dart 196, lifecycle_event.dart 126, weak_object_container.dart 36, lifecycle_log.dart 25 [read].

## Changes since f935876 [read]
- **Removed from the public API:** `AnimationEvents` and `BadgeEvents` (name constants) from `lifecycle_log.dart`. A host that imported them breaks; the changelog says the event-name constants were removed in 1.4.0. Name custom events `<owner>.<moment>` (`lifecycle_registry.dart:148-149`).
- **New events** (`lifecycle_event.dart:35-37`, comment "UNVERIFIED on a device, 2026-12-05"): `appDidBecomeActiveOnScreen`, `didTouchOutside`.
- **New:** `WeakObjectContainer<T>` (`weak_object_container.dart`), `LifecycleRegistry.setWeakObject(key, obj)`, `weakObject<T>(key)`, `isTornDown`, static `isOwnerTornDown(owner)` (`lifecycle_registry.dart:54-86`).
- **New:** `LifecycleCenter.endScrollingAtTeardown(owner)` (`lifecycle_center.dart:162-172`), called first in `runDealloc` (`lifecycle_registry.dart:318`).
- **Mixin:** `touchOutsideLifecycle`, app-resume tracking, M1 and M2 appear fixes (below).

## Registry
- Stored in an `Expando`, owner held through `WeakReference`; no lock (single isolate) [read].
- `addLifecycleCallback<T>(event, callback, {timing, invokeOnce, key})`, `addCustomCallback`, `postLifecycleEvent(name, userInfo:)`, `rearmLifecycleCallback(key:)`, `rearmLifecycleCallbacks(event)`, `cancelLifecycleCallback({identifier|key})`, `cancelAllLifecycleCallbacks`, `addDeallocCallback`, `cancelDeallocCallback`, `cancelAllDeallocCallbacks`, `forwardLifecycleEvents(target, {events})`, `setManualLifecycleDispatch`, `performLifecycle`, `invokeLifecycleCallbacks`.
- `invokeLifecycleCallbacks` and the `cancel*` argument checks (exactly one of identifier or key) are `assert`s, so release builds do not enforce them (`lifecycle_registry.dart:299, 374`) [read].
- `LifecycleTiming.end` is never fired by the mixin; only `performLifecycle` or `invokeLifecycleCallbacks` fire it [read].
- Teardown (`runDealloc`, lines 315-335): global scroll end for a mid-scroll owner, then the teardown blocks in identifier order from a snapshot, then `_weakObjects.clear()`, `_tornDown = true`, then global dealloc observers (`dispatchDealloc`, description string only, never the owner). The class doc says a teardown block can no longer be cancelled once teardown has started: true, because the teardown entries are removed from `_entries` at line 321 before the loop, so `cancelDeallocCallback` inside a block finds nothing and returns false [read].
- Weak objects: `weakObject<T>` returns null for missing, collected, torn-down or wrong type, and removes the key when the object is gone (not when the type is wrong). Keys are dropped at the owner's teardown, after its teardown blocks, so a teardown block can still read them [read]. `WeakObjectContainer.target` returns null once `LifecycleRegistry.isOwnerTornDown(object)`; this makes no registry (Expando lookup only); it keeps identity `==`; the object cannot be num, String, bool, record or null [read].

## LifecycleCenter (global observers)
- `addCallback`, `addCustomCallback`, `cancelCallback`, `whileUserScrolls({key, pause, resume})`, `addDeallocObserver`, `cancelDeallocObserver`, `isUserScrolling`, `reset()` (tests). Owner blocks run first, then global ones; global observers never get teardown events [read].
- `ownerFilter` is a function `(o) => o is MyState` (Dart cannot pass a type for `is`).
- A forwarded event runs only the target's own blocks, so a global observer hears a moment once (`lifecycle_registry.dart:173-175`).

## CYLLifecycleMixin (on State)
- Override `lifecycleRouteObserver` to get appear and disappear events; with null (default) there are none (`lifecycle_mixin.dart:44`). The app must put the same observer in `navigatorObservers`.
- `initState` / `activate` / `deactivate` bracket `super` and fire the move events (viewDidLoad in initState). Blocks for events fired inside `super.initState` must be added **before** `super.initState()` (the example does, `example/lib/main.dart:41-50`). `didChangeDependencies` subscribes the route listener when the route changes.
- RouteAware: `didPush` and `didPopNext` start appearing; `didPushNext` and `didPop` start disappearing. The did event waits for the route animation (push, pop) or secondary animation (covered, uncovered) to reach its end status, or the next frame if it is already there.
- **M1 (new):** `didPush` reads the animation status after the first frame, because under MaterialApp the route is offstage for its first frame and reports a completed animation (`lifecycle_mixin.dart:359-364`). `didPopNext` has no such deferral [read].
- **M2 (new):** `_willDisappear` clears `_appearPending`, so a pop before the push ends gives no viewDidAppear after viewDidDisappear (`:196-202`).
- `viewIsAppearing` is the post-frame callback after `viewWillAppear` (only if the appear is still pending and not disposed).
- `didEnterScreen` / `didLeaveScreen`: fired right after viewDidAppear / viewDidDisappear through `setScreenVisible`, on transitions only; call `setScreenVisible(bool)` yourself for a widget scrolling in and out inside one route (`:272-276`).
- A `WidgetsBindingObserver` is attached lazily, when the first block for one of five events is added (`_bindingEvents`, `:66-72`): safe area insets, view transition, trait collection, memory warning, **appDidBecomeActiveOnScreen**. Mapping: didChangeMetrics to insets (padding compare) and size; brightness and text scale to traits (with previous values); didHaveMemoryPressure to memory; **didChangeAppLifecycleState** to appDidBecomeActiveOnScreen. beforeSuper and afterSuper fire back to back there (no super).
- **appDidBecomeActiveOnScreen (new):** fires when the app state turns to `resumed` from any other state, only if the first resume has already happened (`_hasBeenResumed`: false when attached while the app is not yet resumed, so the cold-start resume is not a return) and only while `_onScreen` is true (`:394-404`). A transition inactive to resumed (for example a system sheet closed) also counts as a return, since only `was == resumed` is excluded [read, unverified on a device].
- **touchOutsideLifecycle(child:) (new):** wraps in a `TapRegion` (`HitTestBehavior.translucent`) and fires `didTouchOutside` on `onTapOutside`; needs the `TapRegionSurface` that WidgetsApp / MaterialApp / CupertinoApp provide. It does not check `_onScreen` [read].
- `layoutLifecycle(child:)` wraps a child in a render proxy that fires viewWill / viewDidLayoutSubviews around `performLayout`. **Do not call setState in those blocks.**
- `scrollLifecycle(child:)` listens to ScrollNotification without consuming it (returns false): a start with drag details begins; the first update without drag details ends the drag with `willDecelerate = true`; the end notification ends scrolling (and the drag with false when the drag had not become a fling).
- `willMoveToWindow` / `didMoveToWindow` are never fired; `viewLayoutMarginsDidChange` is never fired (no source in lib) [read: grep shows no firing site].
- `animated` is true when the route transition duration is non-zero, false while disposing.

## Teardown
`dispose` (`lifecycle_mixin.dart:160-179`): `_removing`, flush pending did events; if the route is still on screen send will/did disappear (pushReplacement and removeRoute give no didPop); detach route and observer; `runDealloc()`; `super.dispose()`. Teardown blocks therefore run deterministically in `dispose`, before the framework's own dispose.

## Tests and example
- `Flutter/test/`: mixin_test 17 tests, observable_test 14, registry_test 16, screen_focus_test 3 (new), weak_object_container_test 6 (new): 56 test declarations counted with grep [read]. Not run.
- Example (`Flutter/example`): device-check app; depends on the package by `path: ..`; one block for every `LifecycleEvent` value on a 400-row list, prints `CYL EVENT <n> <name>`, counts pause/resume through `whileUserScrolls`; uses `material.dart` with `ignore_for_file: deprecated_member_use`. Launch images and icons changed in this range. See also notes-examples-1.md.

## Findings
1. [read] Skill / docs install line: `cyl_dealloc_block_executor: ^1.5.0` is right for pub.dev, but the folder's `pubspec.yaml` says 1.4.0 and `publish_to: none`; the staged publish copy changes both (`scripts/publish-platforms.sh:128`). Version-pinned git dependency users see 1.4.0.
2. [read] On Android, `didHaveMemoryPressure` can arrive more than once per trim [doc: Test-Handoff.md:87].
3. [read] `touchOutsideLifecycle` fires even when the page is not on screen (no `_onScreen` guard), unlike appDidBecomeActiveOnScreen.
