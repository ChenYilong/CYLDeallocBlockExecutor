> **Not reviewed.** AI-generated notes on commit 9dc7539, read 2026-12-16; unverified unless marked reproduced.

# HarmonyOS
HAR module `HarmonyOS/cyldeallocblockexecutor` (`oh-package.json5`, entry `Index.ets`). The `.ts` sources use erasable syntax only, so Node runs them in tests through loader hooks. `entry/` is a demo app.

## Files
registry.ts, center.ts, controller.ts, types.ts, log.ts, weak.ts (new), index.ts (what Node imports), CYLLifecycleBridge.ets (exported by Index.ets only).

## Controller mapping (push model: the page forwards its callbacks)
| Event | Method |
|---|---|
| willMoveToParent, viewDidLoad, didMoveToParent | aboutToAppear() |
| viewWillAppear, viewIsAppearing, viewDidAppear, didEnterScreen | onPageShow(), back to back, animated false |
| viewWillDisappear, viewDidDisappear, didLeaveScreen | onPageHide() |
| viewWillTransition (size changed), viewDidLayoutSubviews | onAreaChange(old, new) |
| viewSafeAreaInsetsDidChange | avoidAreaChanged(insets) |
| traitCollectionDidChange | colorModeChanged(mode); the first value is only a baseline |
| didReceiveMemoryWarning | memoryLevel(level), critical = 2 |
| window moves | windowAttached(), windowDetached() |
| screen visibility | visibleAreaChanged(), setScreenVisible() |
| scroll | scrollStarted(), scrollStopped(); no drag-end source, so stop = end drag (no deceleration) + end |

No source: viewWillLayoutSubviews, viewLayoutMarginsDidChange.

## CYLLifecycleBridge
- `aboutToAppear(initialColorMode?)`: seeds the color mode so the first light-to-dark switch is reported (ColorMode 0 dark, 1 light).
- `attachWindow(win)`: subscribes `windowSizeChange` and `avoidAreaChange` (TYPE_SYSTEM) and unsubscribes in `aboutToDisappear`.
- Forward `onMemoryLevel` and `onConfigurationUpdate` from the UIAbility.

## Teardown
`aboutToDisappear()`: hide if shown, move events, `runDealloc()`. `isDetached` is then true.

## Demo notes
- In `EntryAbility.onBackPressed`, returning true only backgrounds the ability, so nothing is torn down; the demo returns false to destroy it.
- `onConfigurationUpdate` reads the delivered config because `context.config` is still stale then.
- The "Debug: simulate memory level" button exercises the handler only, not system delivery.
- The demo attaches the window only if `EntryAbility.win` (set asynchronously) is ready in `aboutToAppear` [read: Index.ets:35].

## Tests and build
Node: `node --import ./test/register.mjs --test "test/*.test.ts"` (61 / 61 pass, reproduced 2026-12-16 on commit 9dc7539). HAR: `scripts/build-har.sh` (macOS and DevEco-Studio paths). See notes-examples-1.md and notes-evidence-1.md.

## Changes since f935876 (commit 9dc7539)
- **Package name (read):** ohpm name is now `cyl-dealloc-block-executor` (`cyldeallocblockexecutor/oh-package.json5`); the module folder and `module.json5` name stay `cyldeallocblockexecutor`. The demo imports `'cyl-dealloc-block-executor'` (`entry/src/main/ets/pages/Index.ets:1`). The version field still says 1.4.0 while the repo tag is 1.5.2 (read). The commit message of aa89ce8 says the HarmonyOS build is UNVERIFIED; nothing here was built.
- **weak.ts (reproduced by tests, weak.test.ts):** `WeakObjectContainer<T>` holds one object through `WeakRef`; `target`/`isAlive`/`refersTo`. After `runDealloc` of an owner the box reports undefined (module-level `WeakSet` `tornDown`: `markTornDown`, `markAlive`, weak.ts:4-11). The registry exposes `setWeakObject(key, object | undefined)` and `weakObject(key)` (registry.ts:123-133); `runDealloc` clears the map and calls `markTornDown(owner)` (registry.ts:313-315). `markAlive(owner)` runs at re-arm (registry.ts:116), so a re-armed owner is alive again. The two helpers replace one `markTornDown(owner, value)` (Sonar S2301).
- **Gap (read):** `Index.ets` (the ohpm entry) does not export `WeakObjectContainer`, `LogSink`, `CenterOptions`, `KeyOptions`, `AddOptions`, `CustomOptions` or `DeallocOptions`; `index.ts` (Node tests) does export `WeakObjectContainer` and these types. A HAR consumer therefore cannot import the weak box by name (the box is reachable only through `registry.weakObject`).
- **Application and touch events (read):** the demo calls `applicationDidBecomeActive()` from `EntryAbility.onForeground` only after an `onBackground` (not at launch), and `dispatchTouchStart({timestamp})` from a root `onTouch` (TouchType.Down); the list calls `controller.ownerTouchStart`, so a touch outside logs `didTouchOutside`. Both functions are exported by `Index.ets`.
- **Demo window order (read, UNVERIFIED on device):** `EntryAbility.onWindowStageCreate` now loads the page only after `getMainWindow()` resolves or fails, once, through a `loaded` guard, so `Index.aboutToAppear` sees `EntryAbility.win`. This corrects the earlier note that the window might be unset in `aboutToAppear`: the race is closed in source, not run.
- **Build script (read):** `scripts/build-har.sh` copies to an APFS scratch folder, runs `ohpm install --all` and `hvigorw assembleHar` with the DevEco-Studio tools; HAR task for the module, `assembleHap` when the argument is `entry`. Not run (no DevEco).
- **Publishing (read):** ohpm is published by hand (`scripts/publish-platforms.sh harmonyos` only prints steps): build the HAR, set the version in oh-package.json5, `ohpm publish`.

## Verification this round
Ran `node --import ./test/register.mjs --test "test/*.test.ts"` in HarmonyOS/: 61 tests, 61 pass, 0 fail (reproduced). Not run: hvigor build, tsc typecheck, emulator, ArkTS strict compile.
