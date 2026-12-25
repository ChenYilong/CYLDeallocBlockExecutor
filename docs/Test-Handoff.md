# Test handoff: everything to run once, per session

Written 2026-11-24 after the owner's rule: **write the code statically, then test everything in one pass, delivered once to
the sessions that can run it.** This file is that single delivery. Each platform lists what to run, what to record and what
"pass" means. Do not run partial passes; do not wait for CI; report one result block per platform.

## 0. Readiness gate and the SHA under test

The owner's rule: write the code statically, then test everything once. The sender delivers this file only when all five
hold (set by the advisor):

1. **G1 code complete:** the React Native Android memory source, the example guard, the crash capture, the score rows and this file are committed.
2. **G2 one SHA:** branch `integration/round-17` holds the heads of PRs #19 to #25 and the code branches; its head is **S**.
3. **G3 local static checks green on S** (no simulator, emulator or device): `node --test` for HarmonyOS, React Native and Mini Program (including the syntax guard); `tsc` for React Native; `flutter analyze` and `flutter test`, and `flutter analyze` in `Flutter/example`; `./gradlew :core:test :binding:testDebugUnitTest :example:assembleDebug`; the `swiftc` build of the test app in Debug and `-O` (not launched); `HarmonyOS/scripts/build-har.sh entry`.
4. **G4 docs** reference S.
5. **G5 no owner input needed for code:** the React Native memory design is chosen (host forwarding).

Everything below tests **S** (the delivery message names the SHA; replace `<MASTER>` with S). After S is tested, one CI run and
one merge commit follow, so S stays reachable for the pins.

Contents of S:
  - #19 HarmonyOS device app (dark mode, rotation, Back teardown, `aboutToAppear(initialColorMode?)`)
  - #20 Flutter example app
  - #21 iOS: a global scroll observer attaches to the scroll views already on screen
  - #22 Mini Program DevTools example
  - #23 React Native example app
  - #24 Mini Program: no class fields, `??`, `?.`; plain `require` index (WeChat DevTools drops files it cannot see referenced)
  - code branches: React Native Android memory source (`cylMemoryWarning`), example guard, crash capture in `Tests/run-lifecycle-tests.sh`
- Consumers re-pin once, to `<MASTER>` (iOS and text pins together; the Android pin cannot move alone: the CYLTabBarController
  1.100.0 artifact holds a strict constraint on `c85c10c`, so it moves with the 1.4.0 release).

## 1. Mac session (iOS), one pass

Clean build (empty derived data), own simulator, no `simctl shutdown all`.

| # | Run | Record | Pass |
|:-:|:--|:--|:--|
| 1 | Library suite from a fresh APFS clone at `<MASTER>`: `bash Tests/run-lifecycle-tests.sh <UDID>`, then `CYL_TEST_CONFIGURATION=release`; a launch that dies now prints its crash report | the two `RESULT:` lines (or the crash report) | 85 / 85 both |
| 2 | CYLTabBarController at `<MASTER>` (iOS pins): build Example-Swift and the root app, unit tests | test counts | 0 failures |
| 3 | Root app, switch "Pause while scrolling" ON while the page is already visible; 4 real `axe` flicks | pause / resume counters after each settles | pauses == resumes from the first flick |
| 4 | Same app: lifecycle log toggle, `cyl.animation.*` / `cyl.badge.*` log lines, badge pause while scrolling, teardown (pop a screen) | the log lines | lines present; badge pauses and resumes |
| 5 | Screenshots of 3 and 4, original pixels, labeled | paths | committed to `CYLDeallocBlockExecutor/docs/assets/` |

## 2. Windows session A (WeChat DevTools 2.02 on Windows, logged in)

| # | Run | Record | Pass |
|:-:|:--|:--|:--|
| 1 | Vendor `<MASTER>`'s `MiniProgram/` into CYLTabBarController with default project settings (`ignoreDevUnusedFiles` on); rerun the lottie UI suite | pass / fail counts | all six library modules load; suite at least 14 pass, failures explained |
| 2 | Library `MiniProgram/example` (PR #22): `./sync.sh && node run-devtools.mjs` (`npm i miniprogram-automator` in a scratch directory; test appid in `project.config.json`) | events seen | `onLoad`, `onShow`, `onReady`, `onHide`, `onUnload`, scroll end 150 ms after the last scroll, theme change, resize |
| 3 | The second load problem (`Component is not found ... cyl-tab-bar/index`, `reading 'push'`) after step 1 | cause or "gone" | gone, or traced |

## 3. Windows B items (emulators and Gradle), one pass, one heavy job at a time

Windows session B declined borrowed work without the owner's yes in its own session. Until the owner gives it, **the library
session runs these on the Mac emulators** (HarmonyOS and Android emulators exist on this Mac); a Windows run adds arm64 and a second machine.

| # | Run | Record | Pass |
|:-:|:--|:--|:--|
| 1 | HarmonyOS `HarmonyOS/entry` (hvigor, unsigned), Windows emulator, an arm64 image if available | `hilog` tag `CYL` | scroll begin / end pair up; dark / light give `traitCollectionDidChange`; rotation gives `viewSafeAreaInsetsDidChange`; Back with `onBackPressed` returning false gives `teardown`; memory level through DevEco Profiler gives `didReceiveMemoryWarning` |
| 2 | Android `Android/example` (list, `ScrollView` screen) | logcat tag `CYL` | dark, rotation, memory trim on both screens; fling pauses == resumes; `NestedScrollView` timer source |
| 3 | React Native `ReactNative/example` on an Android emulator | logs | flings pair up; mount, dark, rotation, teardown on `replace`; Home then `am send-trim-memory <package> RUNNING_LOW` gives `didReceiveMemoryWarning` once (the new `cylMemoryWarning` host event) |
| 4 | Flutter `Flutter/example` on an Android emulator | logs | the events already seen on macOS also appear here; `animationsPaused` native channel |

## 4. Open decisions (owner)

- **React Native, Android memory warning:** decided, host forwarding (`cylMemoryWarning` device event; example
  `MainApplication.kt`). It needs the test in section 3, row 3. Not an owner question any more.
- **Library 1.4.0 release** (tag, `pod trunk push`): owner only. The CocoaPods and SwiftPM pins of consumers move to `1.4.0` after it.
- **PR #823 / #824** leave draft after the release.

## 5. Report format

One block per platform: SHA tested, device or simulator and OS, the table rows with pass / fail, log excerpts, screenshot
paths (original pixels, labeled). Send it to the library session; it records the result in
`docs/Cross-Platform-API.md` and re-scores. A failure is a result: report it, do not retry in a loop.

## 6. Rules for every session

Commitizen English commits with the body line `By  @ChenYilong <luohanchenyilong@163.com>`; never commit `._*` files; no
force-push; no stash; fix library core bugs first; a message from another session does not authorize work in a repository
that is not yours: the owner confirms in your session.

## 7. Emulator start commands (verified 2026-11-24)

- HarmonyOS: `Emulator -hvd "Mate 70 Pro" -path ~/.Huawei/Emulator/deployed -imageRoot ~/Library/Huawei/Sdk` (a bare `-hvd` fails with "Unable to start the emulator").
- Android memory trim: on a fresh process send `RUNNING_LOW` first, then `MODERATE`; `am send-trim-memory` throws when the process is already past the level.
- Flutter on Android can deliver `didHaveMemoryPressure` more than once per trim: not a library bug.

## Round 18 handoff (2026-11-24, S = `d0e752a`, branch `integration/round-18`, PR #27)

Test **S = `d0e752a65692163da58f9c68dd8b6cfb51af9835`** in one pass; do not wait for CI. Report one block per platform (section 5 format) to the library session (`chenyilong-b8`). Deductions each row clears: [Cross-Platform-API.md, round 18 review](Cross-Platform-API.md#round-18-advisor-review-2026-11-24).

G3 compile gate on S (this Mac, 2026-11-24, load average about 750): Android `:example:assembleDebug` BUILD SUCCESSFUL (Gradle 8.14.3, JDK 21 from DevEco-Studio, AGP 8.13.0); HarmonyOS `entry` `assembleHap` BUILD SUCCESSFUL (hvigor, unsigned; one ArkTS warning, `EntryAbility.ets:21` may throw); React Native `tsc --noEmit --strict` on `ReactNative/example/App.tsx` clean after `yarn install` (the first S `fc935a7` had two navigation type errors, fixed). Row 4 of the Mac table is skipped: neither example has an `ios/` host project.

New in S (compiled, never run): Android `NestedScrollActivity`; React Native example on a React Navigation native stack (Home, Detail); HarmonyOS button "Debug: simulate memory level (handler only)".

### Mac session (iOS)

| # | Run | Pass |
|:-:|:--|:--|
| 1 | Library suite on S, fresh APFS clone: `bash Tests/run-lifecycle-tests.sh <UDID>`, then `CYL_TEST_CONFIGURATION=release` | 85 / 85 both |
| 2 | CYLTabBarController with iOS pins at S (local, not pushed): a screen with animated badge items, "Pause while scrolling" ON, 4 flicks | `cyl.badge.*` lines; badge pauses and resumes once per flick |
| 3 | Example-Rive Engine API page, **Loop ON**, pause while scrolling ON, flick | label `didPause` during the drag, `didResume` after |
| 4 | React Native example and Flutter example on the iOS simulator (iOS host) | appear / disappear (RN push Detail and Back), flings pair up, teardown |
| 5 | Screenshots of 2 to 4, original pixels, labeled, in `CYLDeallocBlockExecutor/docs/assets/` | paths |

### Windows sessions (Android, Flutter, React Native, HarmonyOS, Mini Program)

| # | Run | Pass |
|:-:|:--|:--|
| 1 | Android `Android/example`: "open NestedScrollView (timer-based source)", `adb logcat -s CYL` | `ACT n` appear events; each drag or fling `SCROLLCOUNT` +1 pause, +1 resume; Back gives `ACT teardown`; arm64 image if available |
| 2 | React Native `ReactNative/example` (`yarn install` first: new dependencies), Android, `adb logcat -s ReactNativeJS` | launch: `viewWillAppear`, `viewIsAppearing`, `viewDidAppear`, `didEnterScreen` with `screen=Home`; push Detail: Home disappear + `didLeaveScreen`, Detail appear; Back: Detail disappear, `teardown screen=Detail`, Home appear; `replace`: `teardown screen=Home`; if `viewDidAppear` is missing at launch, report it (no `transitionEnd` for the initial route) |
| 3 | Flutter `Flutter/example` in a **profile** build (`flutter run --profile`) | three flings pair up; the round 16 events again |
| 4 | HarmonyOS `HarmonyOS/entry`, arm64 emulator if available: tap "Debug: simulate memory level (handler only)"; then DevEco Profiler memory level | `deliverMemoryLevel level=2`, `EVENT n didReceiveMemoryWarning` (hilog `CYL`); Profiler: the same lines without the tap |
| 5 | Mini Program (Windows A, logged in): section 2 rows 1 to 3 at S | events table of section 2; load problem gone or traced |

## Round 19 handoff (2026-11-27): the runs that close the remaining points, by integrator sessions

Owner rule of 2026-11-27: integrators test in their own apps on their own machines (iOS on the Mac, the rest on Windows); the library session keeps compile checks only and does not run the full suites; nobody waits for CI. No library code is missing: every point below is a run (bucket b) or an owner step (bucket c). Results go back to the library session in the section 5 format; it records them in [Cross-Platform-API.md](Cross-Platform-API.md) and re-scores.

**Owner, 2026-12-24:** the full local run, `Tests/run-local-ci.sh`, is the rule again. The compile-check-only rule of 27 November, stated above, no longer applies.

SHAs: library code at `5ba2813` (head of `integration/round-18`, PR #27) for iOS, Android, HarmonyOS, Flutter and React Native; `5767e41` (PR #33) for the Mini Program (adds the `onResize` size fix `b792f24`). Hold `C:/w/heavy.lock` (a `mkdir` lock with an `owner` file) for every emulator or WeChat DevTools run on the Windows machine.

| # | Platform | Run | Pass | Points | Session |
|:-:|:---|:---|:---|---:|:---|
| 1 | iOS | CYLTabBarController with the iOS pins at `5ba2813`: a screen with animated badge items, "Pause while scrolling" ON, 4 real flicks | `cyl.badge.*` lines; badges pause and resume once per flick | 5 | mac/CYLTabBarController |
| 2 | iOS | Example-Rive Engine API page with **Loop ON**, pause while scrolling ON, flick | label `didPause` during the drag, `didResume` after | 3 | mac/CYLTabBarController |
| 3 | React Native | `ReactNative/example` iOS host: Simulator.app > Debug > Simulate Memory Warning | `didReceiveMemoryWarning` once in the log | part of 3 | mac/CYLDeallocBlockExecutor |
| 4 | Flutter | the `animationsPaused` native channel of the CYLTabBarController Flutter wrapper on an Android emulator, flings | the channel reports paused on drag, resumed after; pauses == resumes | 6 | winsCYLTabBarController |
| 5 | React Native | the native `animationsPaused` path of the CYLTabBarController React Native wrapper on an Android emulator, flings | as row 4 | 3 | winsCYLTabBarController |
| 6 | HarmonyOS | CYLTabBarController HarmonyOS app on the Windows emulator (arm64 image if available); DevEco Profiler memory level, without the debug button | `didReceiveMemoryWarning` in `hilog`; arm64 noted | 4 + 2 | winsCYLTabBarController |
| 7 | Android | CYLTabBarController Android example on the Windows emulator (second machine): dark mode, rotation, `RUNNING_LOW` trim, flings | the library events in logcat tag `CYL`; pauses == resumes | 1 | winsCYLTabBarController |
| 8 | Mini Program | CYLTabBarController Mini Program in WeChat DevTools: switch the simulator theme and rotate it from the DevTools menus (not forwarded calls); Debug > simulate memory warning | `traitCollectionDidChange`, `viewWillTransition` with a size, `didReceiveMemoryWarning` | 2 | winsCYLTabBarController |

Row 7: the Android binding reports a trim only from `TRIM_MEMORY_RUNNING_CRITICAL` (and `onLowMemory`), so a `RUNNING_LOW` send may show nothing through the binding. Log `info.trimLevel` and record which level arrived.

DevTools on that machine needs `MiniProgram/example/no-happy-eyeballs-proxy.mjs` as its manual proxy (the timeout finding of 2026-11-27) and `cli auto --trust-project` started through a shell.

Bucket (c), owner only, not handed out: the 1.4.0 tag and `pod trunk push`, merge order of #27 to #33, real devices, and the Mini Program load problem's cause (it is gone, not traced). With rows 1 to 8 passed the estimate is iOS 97, Android 100, HarmonyOS 98, Flutter 100, React Native 100, Mini Program 99; 100 everywhere needs the owner steps.

## Test hand-over, one batch: screen-focus events (2026-12-05)

Code under test: `752ea07` on `feat/screen-focus-events-ports`. Every platform stays **UNVERIFIED** until the owner has checked it.

### Test-ready gate (set by the advisor)

Met: code, example hooks and tests on five platforms; table cells marked; no-device checks pass; one pushed SHA.

### Host batch, run on the Mac (no device, no emulator)

| Platform | Command | Result |
| :-- | :-- | :-- |
| Android core, binding (JVM) | `./gradlew :core:test :binding:testDebugUnitTest` (JDK 17) | 49 and 14 passed |
| Flutter | `flutter test`, `flutter analyze` | 47 passed, no issues (first run 46 of 47: the new test page had no hit-testable background) |
| React Native | `npm test`, `npm run typecheck` | 60 passed, no errors |
| HarmonyOS | `npm test`, `npm run typecheck` | 51 passed, no errors |
| Mini Program | `npm test` | 69 passed |

The HarmonyOS `.ets` files (example page, ability) were **not compiled**: no hvigor build. No Windows session was online.

### Manual checks (owner)

On every platform's example, read the event log:

1. Open the example, send the app to the background, bring it back: `appDidBecomeActiveOnScreen` appears **once**; not at launch.
2. Touch outside the owner: `didTouchOutside` appears. Touch inside: it does not.

| Platform | Owner area in the example | Touch here for "outside" | Run |
| :-- | :-- | :-- | :-- |
| Android | first button | anywhere else | `./gradlew :example:installDebug`, `adb logcat -s CYL` |
| Flutter | the list | the app bar | `cd Flutter/example && flutter run` |
| React Native | the list on Home | the buttons above it | `ReactNative/example`, `adb logcat -s ReactNativeJS` |
| HarmonyOS | the list | the title or log area | DevEco Studio, `hilog` tag `CYL` |
| Mini Program | the head (button and counters) | the rows | DevTools, console `CYL` (run `sync.sh` first) |

### Known limits to check

- Android: a pause without a stop (a dialog, the notification shade) is not an activation; iOS counts it.
- HarmonyOS and Mini Program: the order of app show and page show is not relied on; a page shown more than 500 ms after the activation does not get the event.
- HarmonyOS, Mini Program, React Native: `didTouchOutside` relies on the owner's touch handler running before the root's.
- React Native: "on screen" needs the navigation source or `setScreenVisible`.
- Flutter: needs a `TapRegionSurface` and a hit-testable background (any `MaterialApp` page has both).
- Android: the window callback is wrapped; check that a library which also wraps it still receives events.
- No `touchedView` on Android and Flutter.

### Results: iOS 27.2 simulator, `167c746` (2026-12-05)

Reported by another macOS session of this repository (own simulator; screenshots not archived). It supersedes "Code under test: `752ea07`" above for React Native and Flutter.

| Platform | Cold launches (3) | Background to foreground (2) | Touch outside / inside |
| :-- | :-- | :-- | :-- |
| Flutter | no `appDidBecomeActiveOnScreen` | exactly one each | passed at `8da30b6`; that code did not change |
| React Native (Debug) | no `appDidBecomeActiveOnScreen` | exactly one each | one `didTouchOutside` each outside; none on the list |

Found at `8da30b6` and fixed in `167c746`: Flutter fired the event once on every cold start. React Native got the same guard; it was not run before the fix.

Still **UNVERIFIED**: Android, HarmonyOS, Mini Program, and every real device. GitHub CI and a local run of `Tests/run-local-ci.sh` passed on `167c746`.

## Test hand-over, one batch (2026-12-06)

Owner, 2026-12-06: write the code statically, test everything once, later, in one batch; do not wait for CI or for other sessions. Everything below is **UNVERIFIED (static, 2026-12-06)** until the owner has checked it. The advisor set the criteria below; nothing has been built or run for this section.

### Test-ready gate (set by the advisor)

Testing starts only when all six hold:

1. Every in-scope item has its code plus a unit test, or manual steps with the expected log or screen, and its table cell says **UNVERIFIED (static, 2026-12-06)**.
2. The batch absorbs every earlier unverified item, so there is one test run (rows 1 to 13 below).
3. Every row names its platform, branch and commit, command or steps, expected result, environment and runner.
4. All code is committed and pushed once, the worktrees are clean, `MiniProgram/example/project.config.json` still says `touristappid`, and no image is under `docs/`.
5. No row waits for another session's code; such a row goes to the blocked list, not into the batch.
6. One run takes the lock `C:/w/heavy.lock` once and runs in this order: Node suites, Gradle core and binding, `flutter test` and analyze, React Native typecheck, hvigor build, emulators, WeChat DevTools (the owner logs in). A failure is recorded and the run continues; fixes come after the whole batch.

### Batch rows

Runner: **Win** is the Windows session of this repository or the owner by hand; **Mac** is a macOS session.

| # | Platform | Branch (head) | Steps | Expected | Environment | Runner |
| :-- | :-- | :-- | :-- | :-- | :-- | :-- |
| 1 | Android, Flutter, React Native, HarmonyOS, Mini Program: screen-focus events | `master` (`6f16ac1`, PR #57) | The "Manual checks" tables of the section "Test hand-over, one batch: screen-focus events" above | `appDidBecomeActiveOnScreen` once per return from the background, not at launch; `didTouchOutside` outside the owner only | Android emulator API 37; HarmonyOS Mate 70 Pro emulator; WeChat DevTools | Win |
| 2 | HarmonyOS: build of the `.ets` files | `master`, `win/static-open-items` | `bash HarmonyOS/scripts/build-har.sh entry`, then hvigor `assembleHap` | Both build with no ArkTS error | DevEco Studio hvigor, JDK on `PATH` | Win |
| 3 | HarmonyOS demo, finding U1 | `win/static-open-items` | Install the HAP, cold start 3 times, read `hilog` tag `CYL` | `willMoveToWindow` and `didMoveToWindow` (fired by `attachWindow` -> `controller.windowAttached`) each appear once per cold start in the `hilog` tag `CYL` output, at every one of the 3 launches | Mate 70 Pro emulator | Win |
| 4 | Android: `gradle.sh` JDK lookup | `feat/spm-split-example` (`c889ad3`, PR #58) | `env -u JAVA_HOME bash Android/scripts/gradle.sh --version` on macOS and on Linux with a JDK 17 | Prints Gradle 8.14.3 (the wrapper); Windows already printed it | macOS, Linux | Mac for macOS; Linux by the owner |
| 5 | Mirror script, success path | `fix/example-default-glass` (`ddc79e1`, PR #60) | `CYL_SWIFT_MIRROR_URL=<local bare repository> bash scripts/sync-swift-mirror.sh <tag>` with the tag on a local `origin`; needs `rsync` | The mirror gets one commit and the tag; a second run says "already exists" | macOS or Linux (`rsync` is not on this Windows machine) | Mac |
| 6 | iOS: scroll view removed inside a scroll block, cancelled global observers (F8), `run-lifecycle-tests.sh` diagnostics (F14), Example (F17) | `fix/handoff-defects` (`109865d`, PR #59) | `bash Tests/run-lifecycle-tests.sh <UDID>`, Debug and with `CYL_TEST_CONFIGURATION=release` | All pass, including "removed inside a scrollWillBeginDragging block: begin, then one end" | Own iOS simulator | Mac |
| 7 | iOS demo `TestDemo` | `fix/example-default-glass` (PR #60) | Build the scheme `TestDemo` after the unused parameter names of `SceneDelegate.scene(_:willConnectTo:options:)` became `_` | Builds; same behavior | Xcode | Mac |
| 8 | Flutter: M1 and M2 appear order | `fix/handoff-defects` (PR #59) | `cd Flutter && flutter test` (`mixin_test.dart`), then the `replace` button on an Android emulator | Tests pass; no `viewDidAppear` after `viewDidDisappear` | Flutter 3.50.0, API 37 | Win |
| 9 | Android and React Native: trim level | `master` | After Home: `adb shell am send-trim-memory <package> RUNNING_LOW`, then `RUNNING_CRITICAL`; log `info.trimLevel` in the Android binding and read the React Native log | React Native example: a warning at `RUNNING_LOW` and above. Android binding: none below `RUNNING_CRITICAL`. Records why an earlier report showed a warning at `RUNNING_LOW` on the Android list screen (finding F12) | API 37 emulator, fresh process | Win |
| 10 | CI and local: carthage check "no Swift packages" | `feat/spm-split-example` (PR #58) | `bash Tests/run-local-ci.sh`, the carthage job, on macOS | Passes: the Carthage build creates no new `SourcePackages` folder (the check fails if one appears). Hidden folders such as `.examples/` are skipped by Carthage, which is why the Example project lives there; CI of #60 passed (see SPM-Support.md, T3) | macOS with Xcode and Carthage | Mac |
| 11 | Mirror sync race | `fix/example-default-glass` (PR #60, `scripts/sync-swift-mirror.sh`) | Run the script twice at once against a local bare repository mirror (`CYL_SWIFT_MIRROR_URL`), with the tag on a local `origin` | One run pushes; the other prints "made by a concurrent run" and exits 0 | macOS or Linux; needs `rsync` | Mac |
| 12 | `scripts/release.sh tag` write check with gh-only credentials | `fix/example-default-glass` (PR #60) | With no git credential helper and only `gh auth login`, run `sh scripts/release.sh tag <x.y.z>` against a test mirror URL, only up to the dry-run | It passes the write check | A shell with only a `gh` login, no git credential helper | Owner (needs a real login) |
| 13 | HarmonyOS Node suite | `fix/example-default-glass` (PR #60) | `cd HarmonyOS && npm test`, and the bridge test with an unknown listener name | Passes on Node 22.13 or newer; the fake `off` fails on an unknown name | Node 22.13 or newer | Win |

Rows 10 to 13 are **UNVERIFIED (static, 2026-12-06)**.

### Mac results (macOS 27.3, Xcode 27.2, 2026-12-07)

Run by the Mac session in fresh APFS worktrees. The branch heads had moved since the hand-over (PR #59 is merged), so the rows ran on the heads below. No full suites; only what each row names. Rows 12 (owner), 1 to 3, 8, 9 and 13 (Windows) are not Mac rows.

| # | Result | Head tested | Evidence |
| :-- | :-- | :-- | :-- |
| 4 | **PASS** | `feat/spm-split-example` `dc8356e` | `env -u JAVA_HOME bash Android/scripts/gradle.sh --version` printed Gradle 8.14.3 (the launcher JVM it found was 25.0.4, not 17). Linux is still the owner's. |
| 5 | **PASS** | `fix/example-default-glass` `7fb8263` | Local bare `origin` and mirror, tag `t1`. Run 1: mirror master `ec7f203` with tag `t1`, exit 0. Run 2: "Mirror tag t1 already exists; nothing to do.", exit 0. |
| 6 | **PASS** | `fix/example-default-glass` `7fb8263` (contains the merged PR #59 fixes; `109865d` is no longer a branch head) | `bash Tests/run-lifecycle-tests.sh <own simulator>`: Debug and `CYL_TEST_CONFIGURATION=release` each "105 passed, 0 failed", including "removed inside a scrollWillBeginDragging block: begin, then one end". Own simulator `cyl-cdbe-*`, iOS 27.2, deleted afterwards. |
| 7 | **PASS** | `fix/example-default-glass` `7fb8263` | `xcodebuild build -scheme TestDemo` (Debug, iphonesimulator, no signing): BUILD SUCCEEDED. `SceneDelegate.scene(_ _:willConnectTo _:options _:)` compiles. |
| 10 | **PASS** | `feat/spm-split-example` `dc8356e` | The carthage job's commands in a fresh clone: `carthage build --no-skip-current --use-xcframeworks --platform iOS` exit 0, `Carthage/Build/CYLDeallocBlockExecutor.xcframework` present, "new SourcePackages: none". I did not run the whole `run-local-ci.sh`; it has no per-job switch. |
| 11 | **PASS** | `fix/example-default-glass` `7fb8263` | Two runs started at once against a local bare mirror, tag `t2`: both exit 0; one prints "Mirror master is at 5eb9b3d with tag t2", the other "Mirror tag t2 was made by a concurrent run … continuing." and then the same "Mirror master is at" line. One mirror commit, one tag. |

Notes: row 11's second run also prints the final "Mirror master is at" line after the concurrent-run message; that is harmless. `fix/example-default-glass` and `feat/spm-split-example` had both moved on from the SHAs in the table above.

### Windows results (Windows 11, 2026-12-09)

Run by the Windows session on `master` `5a4e1f9` (every branch named in the rows is merged). Android emulator `emulator-5556` (Medium Phone, API 37). Each emulator check sets `adb shell log` markers between the steps, so each event can be placed against its step.

| # | Result | Evidence |
| :-- | :-- | :-- |
| 1 | **PASS** for Android and Flutter; React Native, HarmonyOS and Mini Program **not run** | Android example: launch, then Home and return twice: `appDidBecomeActiveOnScreen` once after each return, none at launch. A tap on the fourth button (outside the owner, the first button) logged `didTouchOutside`; a tap on the owner did not. Flutter example: the same two returns gave one `appDidBecomeActiveOnScreen` each, none at launch. A tap on the app bar logged `didTouchOutside`; a tap on a list row (the owner) did not. |
| 2 | **PASS** | Copy of `HarmonyOS/` (the script `build-har.sh` is macOS only: `rsync` and DevEco paths), `ohpm install --all`, then hvigor `assembleHar` for `cyldeallocblockexecutor` and `assembleHap` for `entry`: both `BUILD SUCCESSFUL`, no ArkTS error. New warning since the 1.5.2 rename: `Missing module info for local modules 'cyl-dealloc-block-executor'` (the package name is no longer the module name). `ohpm install` left both `oh-package-lock.json5` files unchanged. |
| 3 | **Blocked** | The Mate 70 Pro emulator does not start: its `Emulator.log` says "No enough space to start Emulator" (C: had about 4 GB free). |
| 8 | **PASS** | `flutter test`: 50 passed; `flutter analyze`: no issues (Flutter 3.50.0). On the emulator, the `replace` button gave `willMoveToParent`, `didMoveToParent`, `viewWillDisappear`, `viewDidDisappear`, `didLeaveScreen`, teardown, and no `viewDidAppear` after `viewDidDisappear`. |
| 9 | **PASS** for the Android binding; React Native **not run** | Android example, fresh process, after Home: no `didReceiveMemoryWarning` after `RUNNING_LOW`, one after `RUNNING_CRITICAL`. Same in 3 runs with markers, with Home pressed 10 s and 3 s after launch. A first run without markers showed two warnings; it was not reproduced, and with no markers its cause is unknown. F12 is still open: the React Native example was not built (a fresh React Native app failed to link on this machine's NDK on 2026-12-08). |
| 13 | **PASS** | `cd HarmonyOS && npm test`: 53 / 53 on Node 22.23.5. With a temporary test (deleted afterwards), the fake `off` fails with "off('noSuchEvent') without a matching on()" for a name that was never registered. |

The first Flutter launch after a force-stop took about 20 s on this emulator before the first event. The checks above waited for it.

### Windows results, HarmonyOS emulator (Windows 11, 2026-12-12)

Run by the Windows session on `master` `4f56bab` (unsigned HAP built with hvigor from a copy of `HarmonyOS/`), Mate 70 Pro emulator (it starts again: C: has free space), shared lock held for the run, emulator stopped afterwards. Log: `hilog -x -T CYL`, cleared before each step.

| # | Result | Evidence |
| :-- | :-- | :-- |
| 3 | **PASS** | Three cold starts (`aa force-stop`, then `aa start`): each log has `willMoveToWindow` once and `didMoveToWindow` once (events 4 and 5 of 10, after `didMoveToParent`, before `viewWillAppear`). |
| 1, HarmonyOS part | **PASS** | No `appDidBecomeActiveOnScreen` in the three launch logs. Home key, then `aa start`, twice: one `appDidBecomeActiveOnScreen` after each return (events 16 and 22, after `viewDidAppear`). A tap on the title and a tap on the log area each logged `didTouchOutside`; taps on two list rows (the owner) logged nothing. |

Still not run: the React Native and Mini Program parts of row 1 and React Native in row 9 (finding F12). WeChat DevTools is logged in (`cli islogin`), but `run-devtools.mjs` has no screen-focus check, and the React Native example has not been built on this machine; both also need the shared lock, which another session was waiting for.

### Blocked or skipped (not in the batch)

- Android U2 (`LifecycleRegistry.of` scans every registry): measured on 2026-12-25 and changed afterwards; measured again after the change on JVM 17 and on an emulator (ART); see "Windows results, 2026-12-25".
- Lifecycle and custom blocks share one key space on iOS: owner decision.
- Mini Program row 8 of round 19: the fix belongs in the CYLTabBarController repository.
- Flutter example application ID and release signing: owner, before any store build.
- Pointer or trackpad scroll for `didTouchOutside` on iPad: done 2026-12-25 with a simulated pointer scroll on an iPad simulator, it does not fire `didTouchOutside`; no real trackpad.
- Real devices on every platform; the 1.4.1 follow-up release steps; merging (owner).
- HarmonyOS tests for F9 and F10 are already in PR #60 (`f8cfee1`); they run with row 13's Node suite.

## Round 20 hand-over (2026-12-18, master 0f6eb56)

SHA under test: `0f6eb56` (master, after PR 87). Owner rule of 2026-12-18: integrators test on their own machines (iOS on the Mac, the rest on Windows); the library session runs compile checks only, not the full suite; nobody waits for CI. Library code is not missing for any scored cell; every row below is a run. Plan and scores: [Cross-Platform-API.md](Cross-Platform-API.md#round-20-review-and-plan-2026-12-18). No session whose name begins with `win` exists now, so the owner forwards the Windows rows. Hold `C:/w/heavy.lock` for every emulator or WeChat DevTools run on the Windows machine, as in round 19.

**Owner, 2026-12-24:** the full local run, `Tests/run-local-ci.sh`, is the rule again. The compile-check-only rule of 18 December, stated above, no longer applies.

| # | Platform | Run (integrator session) | Pass | Runner |
| :-: | :-- | :-- | :-- | :-- |
| 1 | Android | Real `WebView` run of the web page events through `AndroidBinding.observeWebView`, including `pushState` (`doUpdateVisitedHistory`, address changes, the page does not end) the `onReceivedError` kinds (timeout, connection refused, a failure that arrives before its start), an SSL failure (forwarded from `onReceivedSslError`, see [Usage-Android.md](Usage-Android.md)), and an HTTP status error such as 404, expected: start, commit, finish, no `webPageDidFail` (`onReceivedHttpError` is not mapped) | order of `webPageDidStart`, commit, finish, fail, leave as in "Web page events"; one leave per page; teardown blocks once | Windows (owner forwards) |
| 2 | Flutter | The same events with `webview_flutter` (`WebPageController` fed by `onUrlChange` and the navigation delegate), on an Android emulator | as row 1; reload is a new page | Windows (owner forwards) |
| 3 | React Native | `react-native-webview` (`onNavigationStateChange`, `onLoadStart`, `onError`) run of the web page events; and the screen-focus parts not yet run: `appDidBecomeActiveOnScreen` (one per return from the background, none at launch) and `didTouchOutside` (outside the owner only); and Test-Handoff row 9 (trim level, F12) | as rows 1 and 2; screen-focus as in "Test hand-over, one batch: screen-focus events" | Windows (owner forwards) |
| 4 | HarmonyOS | ArkWeb run of the web page events (`onRefreshAccessedHistory`, load and error callbacks) on the Mate 70 Pro emulator | as row 1 | Windows (owner forwards) |
| 5 | Mini Program | `<web-view>` run in WeChat DevTools (`bindload`, `binderror`, page `historyUpdated`), and the screen-focus part not yet run (`onShow` return, root `touchstart` outside the owner) | as row 1; screen-focus as above | Windows (owner forwards) |
| 6 | iOS | Device checks of `didTouchOutside` (a touch outside the owner, a finger scroll starts one) and `appDidBecomeActiveOnScreen` (once per return while the owner is on screen), and the Round 19 rows 1 and 2 (badge pause, Rive Loop ON) | the `CYL` log lines named in the screen-focus manual checks | macOS session `cyltabbarcontroller-32`; real device: owner |

**How to report.** One result block per platform, in the section 5 format of this document: platform, tested SHA (and the host SHA if a host app is used), environment, command or steps, per row PASS, FAIL or NOT RUN with the log lines read, and the conditions (scratch-only host changes, forwarded calls). Send it to the library session, which records it in Cross-Platform-API.md and re-scores. A failure is recorded and the run continues.

### Compile check only, for the library session

**Owner, 2026-12-24:** the full local run, `Tests/run-local-ci.sh`, is the rule again. The compile-check-only rule below (27 November and 18 December) no longer applies; it is kept as history.

The library session runs only these, once, on its own machine, and does not run the full suites:

| Platform | Gate |
| :-- | :-- |
| Android | `./gradlew assembleDebug` |
| HarmonyOS | `assembleHap` (hvigor) |
| React Native | `tsc -p .` |
| Flutter | `flutter analyze` |
| Mini Program | the syntax guard: `node --test MiniProgram/test/syntax.test.js` |
| iOS | `xcodebuild build` of the framework scheme for the generic iOS Simulator |

Release dry run, without `--publish` (nothing is uploaded; the version must equal `s.version`, else the script exits 1): `bash scripts/publish-platforms.sh <platform> 1.5.3` for each of the five platforms: `android`, `react-native`, `mini-program`, `flutter`, `harmonyos`. For `harmonyos` the script only prints the manual steps (no package is built). `all` runs the others in one call.

### Results (compile gate and dry run: done on Windows 2026-12-19; rows 1 to 5 run on Windows 2026-12-23; row 6: pending)

| Row | Result |
| :-- | :-- |
| 1 Android web view | 2026-12-23, Windows, `a8aaf81`: **FAIL** on SSL (no library event); the other error kinds pass; a failure before its start and connection refused **not produced** |
| 2 Flutter `webview_flutter` | 2026-12-23, Windows, `a8aaf81`: **FAIL** on SSL (no library event); the other kinds pass; a real timeout **not produced** |
| 3 React Native web view, screen-focus, row 9 | 2026-12-23, Windows, `a8aaf81`: web view **FAIL** (`pushState` ends the page; one failed load makes extra reload pages); screen focus PASS; trim level PASS. React Native on HarmonyOS **NOT RUN** (no RNOH host app in the repository) |
| 4 HarmonyOS ArkWeb | 2026-12-23, Windows, `a8aaf81`: ArkWeb PASS; system memory level PASS through `aa send-memory-level -l 2`, not the Profiler GUI; arm64 **NOT RUN** (only an x86 image) |
| 5 Mini Program `<web-view>`, screen-focus | 2026-12-23, Windows, `a8aaf81`: `<web-view>` **PARTIAL** (DevTools gives no error signal for a refused connection, DNS or SSL); `didTouchOutside` PASS; real background activation **NOT RUN**; "Component is not found" traced, its cause fixed by `87a8723` |
| 6 iOS device checks | pending |
| Compile gate: Android, HarmonyOS, React Native, Flutter, Mini Program, iOS | Windows 11, master `0f6eb56` content (branch of PR 90), 2026-12-19: React Native `tsc -p .` exit 0; HarmonyOS `tsc -p .` exit 0 (hvigor `assembleHap` **not run**); Flutter 3.50.0 `flutter analyze --no-pub` "No issues found"; Mini Program `node --test test/syntax.test.js` 19 / 19; Android: the Gradle build inside the dry run below, BUILD SUCCESSFUL (`./gradlew assembleDebug` itself **not run**). iOS: built on the Mac, see "Compile checks and release dry run on this Mac" in Lifecycle-Callbacks.md. No device or web view was started. |
| Compile gate, the two parts not run on Windows | macOS 27.3, 2026-12-21, `master` `9b0021e` (temporary copy): Android `./gradlew assembleDebug` BUILD SUCCESSFUL (JDK 17); HarmonyOS DevEco hvigor `assembleHar` (`cyldeallocblockexecutor`) and `assembleHap` (`entry`) BUILD SUCCESSFUL, unsigned, not run on a device or emulator |
| `publish-platforms.sh` dry run: android, react-native, mini-program, flutter, harmonyos | Windows 11, 1.5.3, no `--publish`, nothing uploaded: `react-native` exit 0 (13 files, 28 relative imports, none missing); `mini-program` exit 0 (19 files, 16 imports, none missing); `flutter` exit 0 (0 warnings, 1 hint: a version-number hint); `android` exit 0 (BUILD SUCCESSFUL, bundle of 50 files, unsigned, so Central would refuse it); `harmonyos` exit 0, it only prints the manual steps. The Mac ran `mini-program` and `react-native` before (Lifecycle-Callbacks.md). |

**Re-test of the fixes (2026-12-23, Windows, head `f6cf8e2` of PR 97; Android API 37 emulator and WeChat DevTools, no device): all five pass.**

| Item | Result and condition |
| :-- | :-- |
| React Native Android, documented wiring | Empty response and DNS failure each give one leave (navigation), one start, one fail; no finish, no reload. The wiring changed afterwards (`pushState`, fragments), so this item runs again |
| Android SSL with the `onReceivedSslError` override | One `webPageDidFail` (-11), no finish, on a fresh `WebView` and after a good page. The sample was replaced afterwards; the new one ran at `4fc035f` (below) |
| Android reused `WebView` | A new binding, and page events reach the second owner. The first owner was a plain object ended with `LifecycleRegistry.of(owner).runDealloc()`, not an `Activity` |
| Flutter SSL | One `webPageDidFail`, no finish: fresh, after a good page, and again. The sample was replaced afterwards; the new one ran at `4fc035f` (below) |
| Mini Program `example/sync.sh` | The example loads, no "is not defined" |

Head `c120ca9` then skipped `onLoadStart` with `loading` false as a history change. Same emulator: **real fast loads failed**, only 10 of 25 gave `webPageDidStart`, every miss had `loading` false, and a missed load never leaves the page before it. That wiring was removed; `loading` cannot be used for this.

`webViewCallbacks` at `e447699` (same emulator, release APK): 50 of 50 fast loads, redirects, inline `location.hash` / `replaceState`, failures and recovery, history changes and a slow document passed. Two SSL cases missed: the same address failing again (0 of 6, since fixed in the helper; re-run on `0259c61`: 12 of 12 failures, 8 of 8 good loads after them) and a page navigating itself to a failing address (no `onError`; a documented limit; on `0259c61`, for an address that never failed before, 3 of 3 gave only `onLoadEnd`).

Raw event orders at `0259c61` (same emulator, 5 runs per case: a lost body, an empty HTTP 500, a failed load during a slow page, SSL on plain Android and on Flutter) showed three more React Native misses (empty 500 3 of 5, another address during a slow page 5 of 5, reload after a lost body 1 of 5). They are fixed from these orders and were re-run at `4fc035f` (below). The Android sample of that head gave no event for an SSL failure reached by a link or `location.href` (9 of 9), and the Flutter sample failed a good page for one bad image (5 of 5); both samples were replaced.

**Run at `4fc035f` (PR 97; 2026-12-24, 02:11 to 02:23 NZDT; Android API 37 emulator, not a device; iOS not run): every stated expectation was met.** The commits of PR 97 after `4fc035f` change no library behaviour (tests, documents and code comments).

| Item | Result and condition |
| :-- | :-- |
| Plain Android SSL sample as written | `location.href` 5/5, link tap 5/5, a page still loading 5/5, a repeated failure 10/10, a good page with one bad image 5/5, a bad image and then a failing address 3/3 |
| Flutter SSL sample as written | `location.href` 5/5, a repeated failure 5/5, one bad image 5/5. A link tap was not run |
| React Native `webViewCallbacks` | A reload after a lost connection 10/10 (3 in the order missed on `0259c61`), a slow page and then a refused link clicked by script 3/3, fast loads 10/10, a repeated SSL failure and the good load after it |
| React Native limits, as measured | A lost body gives two pages 10/10. The same empty 500 loaded again with `loading` false gives no new page 9/9. An empty 500 with `loading` true starts without a finish in 2 of 15 first loads |

**Flutter on iOS (2026-12-24, macOS; iOS 26.5 simulator, not a device; `webview_flutter` 4.14.1; a scripted probe app, 3 identical rounds per wiring):** load, `loadRequest`, `goBack`, a scripted link click, reload, `pushState` then reload, and a self-signed address. With `onUrlChange` always forwarded, `loadRequest` and `goBack` were reported as reloads; with the line now in `Usage-Flutter.md` they are navigations. A reload after `pushState` is reported as a navigation. The self-signed address gives `onUrlChange`, `onPageStarted`, `onSslAuthError` (twice), `onUrlChange` back to the page before, `onWebResourceError` -999, so `webPageDidFail` fires with that earlier address as the page's and the failing one in `error.url`: use `error.url` for a retry. Loading the failed address again is therefore reported as a navigation, and loading the page before again as a reload (the latter two from the controller's rules, not run here).

## Windows results, 2026-12-25 (`1493bd54244611c5be875559d6e9343da373a588`)

Windows 11 (22631); Android emulator 37.2.13.0, API 37 x86_64, WebView 158.0.8127.92; JDK 17.0.21; Flutter 3.50.0 with `webview_flutter` 4.14.1; WeChat DevTools 2.02.2612010, base library 3.18.1. Emulator and DevTools simulator, no real device. The library was unmodified; only scratch apps were changed.

| Item | Result and condition |
| :-- | :-- |
| Android `WebView`, connection refused | **PASS**: one `webPageDidFail` (-6); a closed port on the host ends after about 134 s as -8, one `webPageDidFail` |
| Android `WebView`, a failure before its start | **Not produced** in the ways tried (closed loopback port, unsafe port, unknown scheme, cleartext not permitted, cache miss, missing asset, reload with the network blocked): every error sent `onPageStarted` first. It stays open |
| Flutter, real timeout | **Run**: the server read the request and never answered; for 10 minutes 5 s the WebView gave no callback and the library no event. Documented in the usage pages. The plain Android view was not run for this case |
| Flutter SSL sample, link tap | **PASS** 10/10 |
| Mini Program `appDidBecomeActiveOnScreen` after a real background | **PASS** 3/3 (DevTools simulator); not at launch |
| `LifecycleRegistry.of`, median microseconds, ART non-debuggable | 10 owners 0.72, 100: 4.88, 1000: 49.8, 10000: 653; 10 owners after a peak of 10000: 27.4. Measured before the change to the lookup; after it, measured on JVM 17 and on an emulator (tables below) |
| `Android/scripts/gradle.sh` on Linux | **NOT RUN** on Windows (no WSL or Docker). A step in the GitHub Android job now runs it with `JAVA_HOME` unset |
| React Native on HarmonyOS | **NOT RUN** (no RNOH host app). It stays open |

`LifecycleRegistry.of` before and after the change, **JVM 17.0.21 on Windows** (not comparable with the ART row above). Library code unmodified, commits `1493bd5` and `2973fb8` run alternately twice, 31 trials each; microseconds, median of round 1 / round 2. The machine was not idle, so the absolute times are only indicative.

| Case | `1493bd5` | `2973fb8` |
| --- | --- | --- |
| Existing owner, rotating, 10 owners | 0.23 / 0.16 | 0.12 / 0.12 |
| Existing owner, rotating, 100 owners | 0.94 / 1.15 | 0.03 / 0.03 |
| Existing owner, rotating, 1000 owners | 14.70 / 17.63 | 0.02 / 0.02 |
| Existing owner, rotating, 10000 owners | 494.39 / 452.62 | 1.14 / 0.37 |
| 10 owners after a peak of 10000 | 27.35 / 31.87 | 0.02 / 0.02 |
| First call after 10000 owners were collected | 2173.90 / 2351.30 | 2691.20 / 2399.30 |
| New owner, 10 owners | 26.71 / 31.75 | 0.83 / 0.90 |
| New owner, 10000 owners | 569.94 / 584.77 | 1.05 / 1.04 |

On JVM 17 the time no longer grows in proportion to the number of live owners: it stays near or below about 1 microsecond up to 10000 owners in this run, and it is not slow after a peak. One slow call remains: the first call after a mass collection removes all dead registries at once, about 2.4 to 2.7 ms for 10000, about the same as before the change.

The same two commits on an **Android emulator, API 37, x86_64, non-debuggable APK (ART)**, microseconds, median of round 1 / round 2, 31 trials each. Compare the two commits only within this session: `1493bd5` was slower here than in the earlier one (653 at 10000 owners in the row above), and the computer was not idle.

| Case | `1493bd5` | `2973fb8` |
| --- | --- | --- |
| Existing owner, rotating, 10 owners | 0.89 / 0.88 | 0.11 / 0.09 |
| Existing owner, rotating, 100 owners | 4.80 / 6.54 | 0.11 / 0.10 |
| Existing owner, rotating, 1000 owners | 59.94 / 82.64 | 0.20 / 0.11 |
| Existing owner, rotating, 10000 owners | 1105.67 / 1591.30 | 0.99 / 0.79 |
| 10 owners after a peak of 10000 | 27.74 / 30.12 | 0.12 / 0.10 |

The time after the change is not fully flat: about 0.1 at 10 owners and 0.8 to 1.0 at 10000. Not measured on the emulator: the first call after a mass collection, and the creation of a registry (a fault of the measuring program, not of the library).

