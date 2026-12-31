> **Not reviewed.** AI-generated notes on commit 9dc7539, read 2026-12-16; unverified unless marked reproduced.

# WeChat Mini Program
Plain CommonJS in `MiniProgram/` (registry, center, controller, log, types, weak, index) with hand-kept `typings/*.d.ts`.

## DevTools constraints (enforced by test/syntax.test.js)
- DevTools' es6 compile **silently drops a module** containing `?.(`, logical assignment, private fields or class fields; the guard also bans `??`, `?.` and `catch {`. Static fields are assigned after the class.
- The unused-file filter does not follow `...require()` inside an object spread. `index.js` must use plain `require('./name')` calls, without the .js extension; every module must be reachable.
- `WeakRef` may be missing: `cylWeakRef` then holds the object **strongly**.

The example project sets `es6: false` in `project.config.json`, so a run of the example alone does not exercise the es6 compile that the guard protects against; a consumer app with es6 on does.

## Controller mapping
| Event | Source |
|---|---|
| window moves (owner as window), willMoveToParent, viewDidLoad, didMoveToParent | onLoad |
| viewWillAppear, viewIsAppearing | onShow |
| viewDidAppear, didEnterScreen | onReady the first time, then right after onShow |
| disappear events, didLeaveScreen | onHide |
| viewWillTransition | onResize (size may be nested under .size) |
| traitCollectionDidChange | themeChanged(theme); the first value is only a baseline |
| didReceiveMemoryWarning | memoryWarning() |
| screen visibility of a node | observeScreen(selector) via IntersectionObserver |
| scroll events | onPageScroll; 150 ms of quiet (scrollEndDelay) ends it, willDecelerate false |
| teardown | onUnload |

No source: layout events, safe-area insets, layout margins.

## withLifecycle(options)
Wraps **Page** options: onLoad, onShow, onReady, onHide, onUnload, onResize, onPageScroll. The controller runs **before** the original for onLoad and **after** it for the rest, so blocks added inside onLoad miss the load events. Register on `LifecycleRegistry.of(page)` before onLoad. The controller is `page.cylController`. Theme and memory callbacks must be forwarded by hand.

## Example and DevTools runner
- `sync.sh` copies the library into `miniprogram/cyl/` (git-ignored): a mini program cannot require files outside its root.
- `run-devtools.mjs` drives DevTools with miniprogram-automator. Needs a logged-in DevTools, the service port and an accepted appid (`CYL_APPID`; the config file is restored afterwards).
- Windows: Node refuses to spawn `cli.bat` without a shell, so the runner starts `cli auto --trust-project` through a shell, connects to port 9420 and polls for the first page.
- `Page.callMethod` failed on DevTools 2.02 Windows, so the runner uses `mini.evaluate`. Theme and resize are **forwarded calls**, not real system events.
- `no-happy-eyeballs-proxy.mjs`: on a high-latency link DevTools' Node address racing times out; this local proxy works around it.
- The demo never calls wx.offThemeChange / offMemoryWarning, and its global observer closes over the page (demo only) [read].

## Tests
`node --test "test/*.test.js"`: 78 / 78 pass, headless (reproduced 2026-12-16 on commit 9dc7539; includes syntax.test.js).

## Changes since f935876 (commit 9dc7539)
- **weak.js (reproduced by tests):** `WeakObjectContainer` (target, isAlive, refersTo), `cylWeakRef` (WeakRef or a strong holder when WeakRef is missing), `markTornDown(owner)` (weak.js:53). After the owner's `runDealloc` (onUnload) the box sets `gone`, drops the reference and returns undefined from then on; this also frees the strong reference on engines without WeakRef (weak.js:29-40). There is no `markAlive` here (the HarmonyOS port has one), so a re-armed owner stays gone; for a page this is fine because onUnload happens once (read).
- **Registry (read):** `setWeakObject(key, object)` treats both undefined and null as removal (registry.js:70-72, fix 08c07a6); `weakObject(key)` drops the entry once the object is gone (registry.js:76-80); `runDealloc` clears the map and marks the owner (registry.js:279-281). Typings: `typings/weak.d.ts`.
- **index.js (read):** requires './weak' and adds only `WeakObjectContainer` to the exports through `Object.assign`, with no spread (index.js:7-10). So `cylWeakRef` and `markTornDown` are not part of the public surface.
- **Example (read):** `app.js` calls `applicationDidBecomeActive()` from `App.onShow` only after an `onHide`; the other example edits are lint-only (String.raw paths, optional chaining, `catch {` in the runner, which is Node and not part of the mini program bundle).
- **Package name (read):** npm name is `cyl-dealloc-block-executor-miniprogram`; `MiniProgram/package.json` is `private`, version 1.4.0, and `scripts/publish-platforms.sh` rewrites it at stage time (name, version, files, repository) and copies `docs/Usage-MiniProgram.md` as the README.
- **Risk (read, not reproduced):** the publish file list is `index.js center.js controller.js log.js registry.js types.js typings` (scripts/publish-platforms.sh:194) and does not name `weak.js`, yet `index.js` and `registry.js` require it. The script's own tarball check ("relative imports checked / missing") would fail the Mini Program publish; if that check were bypassed the package would not load. React Native's list was not checked.

## Verification this round
Ran `node --test "test/*.test.js"` in MiniProgram/: 78 tests, 78 pass (reproduced). Not run: WeChat DevTools, `run-devtools.mjs`, `npm pack`, a real device.
