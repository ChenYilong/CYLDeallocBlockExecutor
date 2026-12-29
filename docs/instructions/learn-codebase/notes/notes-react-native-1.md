> **Not reviewed.** AI-generated notes on commit 9dc7539, read 2026-12-16; unverified unless marked reproduced.

# React Native
`ReactNative/src` in TypeScript, package name `cyl-dealloc-block-executor-react-native` (renamed from `cyl-dealloc-block-executor` since f935876), version 1.4.0 in `package.json`, `"private": true`, `react-native` an optional peer, `main` is `src/index.ts` (read only, `ReactNative/package.json`). `erasableSyntaxOnly` (`tsconfig.json`) lets Node 22 run the sources and tests directly. Public docs say it is on npm since 1.5.0 (`docs/Usage-ReactNative.md:12`); the version bump happens outside this folder (unverified: `scripts/publish-platforms.sh` and `.github/workflows/publish-platforms.yml:57-77` not read in full).

## Files
| File | Role |
|---|---|
| registry.ts | LifecycleRegistry, one per owner (WeakMap, `registry.ts:42`): lifecycle, custom and teardown blocks, keys, forwarding, weak objects |
| center.ts | LifecycleCenter: global observers, `whileUserScrolls`, dealloc observers, `endScrollingAtTeardown` |
| controller.ts | LifecycleController; every platform source is injected (PlatformSources); `mountLifecycle`; `dispatchTouchStart` |
| weak.ts | WeakObjectContainer (new): WeakRef box whose `target` is `undefined` when collected **or torn down** |
| types.ts / log.ts | LifecycleEvent (25 names, the last two appended), LifecycleInfo; LifecycleLog (off by default, sink replaceable) |
| native.ts | the only file that imports react and react-native: `createNativeSources`, `useLifecycle`; not run by the Node tests |
| index.ts | public exports; **no** native.ts, so `useLifecycle` needs the deep import `.../src/native` (`docs/Usage-ReactNative.md:40`) |
| typings/react-native.d.ts | small stub so typecheck needs no react-native install |

Changes since f935876 [read only]: `index.ts` drops `AnimationEvents` and `BadgeEvents` exports (log.ts shrank by about 20 lines) and adds `WeakObjectContainer`, `dispatchTouchStart`, `TouchStart`; `useLifecycle` returns `onTouchStart` in addition to `registry`, `onLayout`, `scrollHandlers`, `setScreenVisible` (`native.ts:~52`).

## useLifecycle(owner, { navigation, safeAreaInsets, navigationMode })
- Mounts a new controller in an effect, unmounts in cleanup, so StrictMode mount, unmount, mount works: the simulated unmount runs the teardown blocks, which are then gone; `registry.markMounted()` makes the owner alive again (`controller.ts:155`, `registry.ts:113`).
- The effect depends on the **identity** of `owner`, `navigation`, `safeAreaInsets`, `navigationMode` (`native.ts:~50`): an unstable value remounts and runs the teardown blocks while the component lives. The doc comment now says so. The option that picks the mode is `navigationMode` (the old comment said `navigation: 'immediate'`, fixed).
- A block added after the mount misses the load events (`willMoveToParent`, `viewDidLoad`, `didMoveToParent` fire in `attach()`): add it before the hook's effect runs (the example registers during render, once, via a ref).
- `navigation` is typed `NonNullable<PlatformSources['navigation']>`: any object with `addListener`.

## Sources (controller.ts)
- **Navigation**: `focus` opens will + isAppearing, `blur` opens will disappear. `stack` mode (default): `transitionStart` / `transitionEnd` with `data.closing` give the will and did events; tab navigators send no data and count as appear. `immediate`: focus runs will, isAppearing, did back to back and blur runs will, did (`controller.ts:364-390`). A state machine (`appear`: idle, will, is, did; `disappear`: idle, will, did) keeps the order whichever source arrives first. `animated` is true only in stack mode.
- App foreground and background never fire appear events. `appDidBecomeActiveOnScreen` comes from AppState `change`: fires only on a return to active (not the cold-start first active) and only when the owner is on screen (`controller.ts:299-318`). Needs an attached navigation to know "on screen"; marked UNVERIFIED on a device in `types.ts`.
- **Lazy**: sources are subscribed when the first block for their event is added (`onRegister`) or in `attach()`, and removed in `detach()`.
- **Memory**: iOS: AppState `memoryWarning`; other platforms: DeviceEventEmitter event `cylMemoryWarning` (`MEMORY_WARNING_EVENT`) that the host emits. Never both (`controller.ts:353-360`). Without the host forwarding the event is simply unfired.
- Dimensions give `viewWillTransition` (size change) and, with Appearance, `traitCollectionDidChange` (colour scheme or font scale change). Safe-area insets need an injected `safeAreaInsets` source (`createNativeSources` does not supply one). `viewLayoutMarginsDidChange`, `viewWillLayoutSubviews` and the window events have no source. `viewDidLayoutSubviews` comes from `onLayout`.
- **Scroll** (new): `scrollHandlers` spread onto ScrollView / FlatList. Begin-drag fires `scrollWillBeginDragging`; end-drag computes `willDecelerate` from a non-zero `nativeEvent.velocity` and fires `scrollDidEndDragging`, plus `scrollDidEndScrolling` at once when false; momentum end fires the end only if it was decelerating and not dragging (`controller.ts:193-214`). The center tracks scrolling owners via WeakRef; `whileUserScrolls(pause, resume, {key})` uses keys `<key>.pause` / `<key>.resume`.
- **Screen visibility**: `didEnterScreen` / `didLeaveScreen` follow `viewDidAppear` / `viewDidDisappear`; call `setScreenVisible(bool)` for items scrolling in and out. Transition-only.
- **Touch outside** (new): spread `onTouchStart` on the owner's view and put `onTouchStart={dispatchTouchStart}` on the root view. A global `mounted` set (`controller.ts:104`) feeds `rootTouchStart`; the touch is matched by `timestamp:identifier`. An owner whose `disappear` is 'did' hears nothing. A screen that spreads no `onTouchStart` (Detail in the example) hears every root touch as outside.

## Registry rules (registry.ts)
One identifier counter per owner; blocks run from a snapshot in identifier order; adding with a key replaces the block under that key (lifecycle, custom and teardown keys are separate); keyed blocks are skipped by cancel-all and re-arm-by-event; `invokeOnce` plus re-arm; `setManualLifecycleDispatch` + `invokeLifecycleCallbacks` + `performLifecycle`; `forwardLifecycleEvents(target, events?)` holds the target weakly and forwards without telling the global observers twice. `runDealloc()`: ends scrolling for the center, runs the teardown blocks once, clears weak objects, marks the owner torn down, notifies dealloc observers with a description (never the owner). `setWeakObject(key, obj)` / `weakObject(key)` (new) report `undefined` after teardown.

## Teardown
`detach()`: flush pending did events; if visible (`appear === 'did'`) send the disappear events (pop and replace give no blur); `willMoveToParent` / `didMoveToParent` with `parentAttached=false`; remove sources; `runDealloc()`.

## Example (ReactNative/example)
React Native 0.88 [doc], native stack with Home (400-row FlatList) and Detail; `App.tsx` registers one block per `LifecycleEvent` and logs `CYL EVENT n name [willDecelerate=..] screen=...`, `CYL SCROLLCOUNT pauses=.. resumes=..`, and `CYL EVENT teardown`. Changes since f935876: Home spreads `onTouchStart`, root view has `dispatchTouchStart`, the navigation type is derived from `useLifecycle`'s parameters. `MainActivity` calls `setTheme(R.style.AppTheme)` (leaves the launch theme) then `super.onCreate(null)` (react-native-screens crashes when restoring fragments). `MainApplication.onTrimMemory` emits `cylMemoryWarning` from RUNNING_LOW (not UI_HIDDEN); the Android binding itself starts at RUNNING_CRITICAL (comment in the file). iOS host (`AppDelegate`, `SceneDelegate`, Podfile, `CylDeallocExample.xcodeproj`): `SceneDelegate.bundleURL()` reads the Metro port at run time (env `RCT_METRO_PORT`, then the `RCTMetroPort` Info.plist key; an explicit `RCT_jsLocation` wins). New launch picture, launch colours, app icons on both platforms (`resources` rule). The example README now describes the iOS host, the Metro port, and the memory forwarding (the old claim "there are no iOS host files" is gone).

## Tests
`cd ReactNative && node --test "test/*.test.ts"`: **69 / 69 pass, reproduced** on Node 22 (was 56 at 505d187). Files: controller, focus (new), observable, registry, weak (new). Fake platform sources only: no device behaviour is covered, and native.ts is not loaded. `tsc -p .` (typecheck) was **not run** (no node_modules, no install allowed).

## Findings
- `didTouchOutside` on a screen without `onTouchStart` fires for every touch, including those inside it [read only, `controller.ts:222-227`].
- `useLifecycle` is not exported from `index.ts`; the package has no `exports` map, so the deep import works in Node, but Metro compiling TypeScript from `node_modules` is unverified [read only].
- Teardown blocks added once during render (the example pattern) are lost after a StrictMode simulated unmount, because `runDealloc` removes them; lifecycle blocks survive [read only, `registry.ts:306-307`].
- `onScrollEndDrag` relies on `nativeEvent.velocity`; if a platform omits it, `willDecelerate` is false and `scrollDidEndScrolling` fires at drag end, then once more at momentum end only if momentum begin set `decelerating` [read only, unverified on devices].
