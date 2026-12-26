# Handoff: your next focus is to get CI green, release 1.4.1 through PR #55, then fix the open iOS and Flutter bugs

Written 2026-12-04 (week 1 of December) for the next developer of CYLDeallocBlockExecutor.

Folder rule: `docs/todo/<year><month><week of month>` with week = `ceil(day / 7)`, so `20261201` is December 2026, week 1. This week's folder holds **one file only**: append to this file, do not add another one.

Evidence marks: **[V]** checked in files, GitHub or the registry on 2026-12-04 (nothing was run unless stated); **[D]** claimed by a repository document and not re-checked.

Read first: [AGENTS.md](../../../AGENTS.md), [instructions.md](../../../instructions.md), and the task log and design in [Lifecycle-Callbacks.md](../../Lifecycle-Callbacks.md).

## 0. Do these first, in order

- [x] **Get PR [#55](https://github.com/ChenYilong/CYLDeallocBlockExecutor/pull/55) green.** `master` (`1191563`) is red: job "SPM + Example build" fails with `Unable to find a specification for CYLAnimatedItem` ([run 46892462481](https://github.com/ChenYilong/CYLDeallocBlockExecutor/actions/runs/46892462481)) [V]. CocoaPods trunk is read-only [D]; #55 moves the Example and CI to SwiftPM. At head `0bc1b8e` several macOS jobs had no result yet [V]. **Done: green on `b59d6dd`.**
- [x] **Owner decision: merge #55**, then tag `1.4.1` and run the release ([Release.md](../../Release.md)). `release/1.4.1` has newer notes than `master`; read its task log. **Done 2026-12-05: merged (`0cd5f33`), tag `1.4.1`, Release run green.**
- [x] Before tagging: the repository secret `SWIFT_MIRROR_TOKEN` is set and `COCOAPODS_TRUNK_TOKEN` is not [V]. #55 removes the trunk publishing step [D]. **Done: the Release run pushed the mirror tag.**
- [x] Fix the open source defects in section 5 (iOS first, then Flutter). **Done 2026-12-05 for iOS F8, teardown mid-scroll, F14, F17 and Flutter M1 / M2; the other rows of section 5 stay open.**
- [ ] TODO Take over the owner-only items in section 8 before the current owner leaves.

## 1. Where the project is

- **1.4.0 is released** (2026-12-02): GitHub Release, CocoaPods trunk, and the SwiftPM mirror [CYLDeallocBlockExecutor-Swift](https://github.com/ChenYilong/CYLDeallocBlockExecutor-Swift) tagged `1.4.0` [V]. Flutter is not on pub.dev and React Native is not on npm [D].
- **Open pull requests:** #55 (`release/1.4.1`) and the one that adds this file. #54 is closed; its commits are inside #55 [V].
- **GitHub issues:** none open [V]. History: [Issues.md](../../Issues.md).
- PRs #44 (launch picture) and #45 (Windows free-RAM scripts) were closed because they were merged into #39, which is on `master` [V].

## 2. Scores (advisor estimate, 2026-12-04)

Estimated from repository documents and live CI and PR state. Nothing was re-run.

| Measure | Score |
| :-- | --: |
| Feature effect (six platforms) | **95 / 100** |
| Release readiness (distance to releasing 1.4.1) | **78 / 100** |

### Release readiness: the 22 missing points

| Points | Miss point |
| --: | :-- |
| 8 | CI is not green: `master` is red; #55 macOS jobs had no result yet |
| 5 | #55 is not merged, tagged or released. The Release workflow (publish, GitHub Release, mirror) has never run end to end. No `COCOAPODS_TRUNK_TOKEN`; trunk is read-only |
| 3 | SwiftPM gate 5 is open: CYLTabBarController and CYLSearchViewController are not on one URL and tag. README and [Usage-iOS.md](../../Usage-iOS.md) give the main URL, [Release.md](../../Release.md) tells dependents to use the mirror URL |
| 3 | Source defects still open: iOS F8, teardown mid-scroll, F14, F17; Flutter M1, M2 |
| 2 | Unverified: no real device on any platform, HarmonyOS system memory level and arm64, React Native iOS memory warning, Rive with Loop ON, badge pause |
| 1 | `master` is unprotected; which checks are required is undecided |

### Effect per platform

| Platform | Documented | Advisor | Missing |
| :-- | --: | --: | :-- |
| iOS | 89 | 87 | F8, teardown mid-scroll, badge pause, Rive Loop ON, consumer re-pin, real device |
| Android | 100 | 99 | Real device; emulator runs only |
| HarmonyOS | 93 | 93 | System memory level (3), arm64 (2), real device (2) |
| Flutter | 100 | 95 | M1, M2; emulator only |
| React Native | 99 | 99 | iOS memory warning |
| Mini Program | 97 (one record says 96) | 96 | Theme and resize were forwarded calls; the old load failure was never traced |

Documented source: [Cross-Platform-API.md](../../Cross-Platform-API.md). Its coverage score (205 / 205) counts filled API-and-test cells, not device proof. SwiftPM completeness is **94 / 100 on `release/1.4.1` only**; [SPM-Support.md](../../SPM-Support.md) on `master` still says 43 [V].

## 3. Open branches

Progress means "toward merged, or confirmed redundant and deletable".

| Branch | Progress | TODO |
| :-- | --: | :-- |
| <https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/release/1.4.1> | 85% | PR #55, 30 commits ahead. Green CI, merge, tag, release (owner) |
| <https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/docs/spm-tabbar-1.100.2> | 95% | Fully contained in `release/1.4.1` [V]. Delete after #55 merges (owner OK) |
| <https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/win/launch-picture-nonios> | 90% | This handoff, its task log and two HarmonyOS lock files. Review CI, merge (owner) |
| <https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/docs/effect-score-round-16> | review | PR #17 merged, but 5 patches have no twin on `master` [V]. A November spot check found the Mini Program typings present [D]. Compare, then delete (owner OK) |
| <https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/android-device-run> | review | 5 patches not matched on `master`, including `548f27d` "report configuration changes from the delivered configuration" [V]. Check that fix is present before deleting. Several commit messages are pasted chat or image notes in a public repository: review them |
| <https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/android-device-scroll-fragment> | review | Same 5 commits plus the fragment and ScrollView examples (`3b38ca7`, `daea826`); a November spot check found those examples on `master` in other commits [D] |
| <https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/lifecycle-callbacks-android> | superseded | Old first design under lower-case `android/` (PR #13 closed). Never merge it: it collides with `Android/` on case-insensitive disks. Delete (owner OK) |
| <https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/wip/harmony-har-miniprogram-wrappers> | superseded | Old work in progress (PR #32 closed). Only `wrap.js` may be worth porting [D] |

All other remote branches have no commit that `master` lacks [V]: 100%. Delete them only with the owner's OK.

## 4. All TODOs

### Release, dependencies and CI

- [x] TODO Items of section 0. Done except the owner-only line (section 8).
- [x] TODO Move CYLTabBarController and CYLSearchViewController to one URL and `from:` tag; never both URLs in one dependency graph. Done: both use `https://github.com/ChenYilong/CYLDeallocBlockExecutor-Swift.git` `from: "1.4.0"` (CYLTabBarController tag 1.101.1, CYLSearchViewController `master`, checked 2026-12-09). Gate 5 is closed.
- [x] TODO Decide the dependents' URL (main or mirror) and make README, Usage-iOS and Release agree. Done 2026-12-09: the dependents already use the mirror (the owner's mirror decision of 2026-12-03). README, Usage-iOS and Release now say that a graph with CYLTabBarController or CYLSearchViewController uses the mirror URL, and never both URLs.
- [x] TODO Read the `INFO scene rotation seen` lines in CI for the flaky lifecycle test ([task log](../../Lifecycle-Callbacks.md)). Done 2026-12-09: CI run 48013895643, job "Lifecycle tests (debug)", both swizzle orders: `scene rotation seen: true, after 0.1 s, orientation now 3`, then `PASS viewWillTransition with size`; 105 / 105 each.
- [x] TODO Confirm the documents-only CI rule on real GitHub runs ([ci-cd.md](../../instructions/ci-cd.md)). Done 2026-12-09: run 47657606012 (docs-only push `bae8217`) ran only `changes` and skipped the 10 other jobs in 11 s; run 48042247842 (merge of #68, same files as the green PR head) took 21 s. Run 47653173466 (docs-only `52702bf`) ran in full, as designed: its parent added a workflow file that had no green run yet.
- [ ] TODO Protect `master` and choose the required checks (owner).
- [x] TODO Remaining SwiftPM points: Carthage downloads, CocoaPods `:tag` consumer, folding a section again, repository share (see `release/1.4.1`). Done: Carthage downloads none (2026-12-06, option A); `:tag` consumer built (1.4.0, 2026-12-05) and an Objective-C app ran with 1.5.2 (2026-12-09, ran on an own iOS 17.5 simulator: the screen turned green, so the dealloc block ran; on iOS 27.2 the test app does not start ("UIScene life cycle is required"), a defect of the test app, not of the library); folding again checked 2026-12-05; repository share: the mirror at 1.5.2 is 140 KB of history and a 116 KB checkout of 11 files (2026-12-09). Only the metadata row stays open (not possible in SwiftPM).
- [ ] TODO Is a 2.0.0 line still planned? The event-constant removal shipped inside 1.4.0 as a breaking change.
- [ ] TODO Consumers define their own event-name constants (Android, Mini Program).
- [ ] TODO [LICENSE](../../../LICENSE) copyright line names another project (deliberately not edited; owner).

### iOS (macOS)

- [x] F8, teardown mid-scroll, F14, F17 (section 5). **Done 2026-12-05.**
- [ ] TODO Rive Engine API page with Loop ON; badge pause while scrolling.
- [x] Done 2026-12-25 on an iOS 27.2 simulator (private call from lldb, no device): React Native iOS memory warning.
- [x] Done 2026-12-25 with a simulated pointer scroll on an iPad simulator: it does not fire `didTouchOutside`; no real trackpad.
- [ ] TODO Test iOS 15, 16, 18 and the landscape Example UI. Checked 2026-12-09: the Example (clean build of `5a4e1f9`) launches on an own iOS 17.5 simulator (iPhone 15 Pro) with the three sections and the tab bar. Blocked: the iOS 15.0 runtime is "not supported on hosts after macOS 14.99" (this Mac has macOS 27.3); iOS 16 and 18 runtimes are not installed (downloads need the owner's OK). Landscape not checked.
- [ ] TODO Look at the system launch screen; build the Flutter and React Native iOS launch screens.
- [x] TODO Check Objective-C consumers through CocoaPods. Done 2026-12-09: an Objective-C app (`Tests/SPMConsumers/.ObjCApp` with the package reference removed) with `pod 'CYLDeallocBlockExecutor', :git => …, :tag => '1.5.2'`, `use_frameworks!`, CocoaPods 1.17.0: `pod install`, simulator build, launch on an own iOS 27.2 simulator (ran on an own iOS 17.5 simulator: the screen turned green, so the dealloc block ran; on iOS 27.2 the test app does not start ("UIScene life cycle is required"), a defect of the test app, not of the library).
- [x] DONE 2026-12-08: `Free-RAM.sh --yes --reset-lock` ran in full; `macos-display.sh` was replaced by `macos-display.swift` (PR #66).

### Android and HarmonyOS (Windows or any machine)

- [ ] TODO See the launch layout below Android 12 (needs an API 30 or lower image).
- [ ] TODO HarmonyOS: system memory level through DevEco Profiler; arm64 emulator; real device.
- [x] TODO Add HarmonyOS unit tests for F9 and F10. **Done 2026-12-06:** `HarmonyOS/test/bridge.test.ts` (Node, fake window; the device behaviour is not checked by it).
- [ ] TODO Verify the two new lock files (`HarmonyOS/oh-package-lock.json5`, `HarmonyOS/entry/oh-package-lock.json5`) on macOS. They were generated by `ohpm install` on Windows.
- [ ] TODO Real Android device; run the F4 to F6 paths and the Flutter `pushReplacement` fix on it.

### React Native, Flutter, Mini Program

- [ ] TODO Check the React Native example's first page after the launch screen with Metro running.
- [ ] TODO Replace the Flutter example's template application ID and release signing before any store build (`Flutter/example/android/app/build.gradle.kts`).
- [x] TODO Mini Program round 19 row 8: the CYLTabBarController wrapper forwards none of the three events. Done in CYLTabBarController 1.100.5 (read in the source, [1.100.6 requests](../20261206/CYLTabBarController-1.100.6-Requests.md)); not run in WeChat DevTools: UNVERIFIED.
- [ ] TODO Plus-button animation and a tab selected while paused: never observed.
- [x] Port `didTouchOutside` and `appDidBecomeActiveOnScreen` to the five ports, if the owner decides so. **Done 2026-12-05 (pull request 57); Android, HarmonyOS, Mini Program and real devices unverified.**

### Tooling

- [ ] TODO (new, 2026-12-09) `Tests/SPMConsumers/.ObjCApp` has no scene life cycle, so on iOS 27 it exits at launch ("UIScene life cycle is required"). CI only builds it. Add a scene manifest and a scene delegate so it can run on iOS 27.

- [ ] TODO Free-RAM scripts: the restart tests were not rerun after the rebase onto `master`; the root `Free-RAM.ps1` had only a dry run ([Free-RAM.md](../../Free-RAM.md)). They close applications: read the document first.

## 5. Bugs

No GitHub issue is open. "Source" below means seen in the source code, not reproduced.

| Bug | Why not fixed | Fix plan | Approach | Documents |
| :-- | :-- | :-- | :-- | :-- |
| `master` CI: `CYLAnimatedItem` specification not found | Fix waits in #55 | Merge #55 | Dependencies from git tags / SwiftPM | [task log](../../Lifecycle-Callbacks.md) |
| iOS F8: a global observer cancelled during a dispatch still runs once [source] | **Fixed 2026-12-05 (PR #59).** Before: Left to macOS | macOS | Align with the ports: check cancellation before each call | [findings](../../learn-codebase/learn-codebase-2026-11-29/09-findings.md) |
| iOS: teardown mid-scroll leaves a global pause without a resume [source] | **Fixed 2026-12-05 (PR #59).** Before: Left to macOS | macOS | Send `scrollDidEndScrolling` to global observers in the observer teardown | [Cross-Platform-API.md](../../Cross-Platform-API.md) |
| iOS: lifecycle and custom blocks share one key space, so one replaces the other; ports differ [source] | No decision | Decide, then fix with tests | Separate key spaces, or document it | [new findings](../../learn-codebase/learn-codebase-2026-11-29-mac/01-new-findings.md) |
| Flutter M1: under `MaterialApp`, `viewDidAppear` fires after the first frame of a push [source] | **Fixed 2026-12-05 (PR #59).** Before: No reason recorded | Fix with M2 | Read the animation status after the first frame | [new findings](../../learn-codebase/learn-codebase-2026-11-29-mac/01-new-findings.md) |
| Flutter M2: a pop before the push ends sends `viewDidAppear` after `viewDidDisappear` [source] | **Fixed 2026-12-05 (PR #59).** Before: None documented | Fix with M1 | Clear the pending appear flag in will-disappear | same |
| Android M3: `Android/scripts/gradle.sh` picks Gradle 9.9.2, which cannot apply AGP 8.13 [source] | **Fixed (checked 2026-12-09):** the script runs the wrapper (8.14.3) with JDK 17+; local CI `android` passed on 2026-12-08. Before: None documented | Fix the script | Use the wrapper (8.14.3) with JDK 17 | same |
| iOS test script F14: `set -e` can exit before the missing-result crash report [source] | **Fixed 2026-12-05 (PR #59).** Before: Left to macOS | macOS | First check whether `simctl` returns non-zero | [findings](../../learn-codebase/learn-codebase-2026-11-29/09-findings.md) |
| iOS Example F17: reads an ivar through the unretained owner in dealloc; `didReceiveMemoryWarning` omits `super` [source] | **Fixed 2026-12-05 (PR #59).** Before: Left to macOS | macOS | Capture the value first; call `super` | same |
| React Native host forwards memory trim from `RUNNING_LOW`; the Android binding needs `RUNNING_CRITICAL` [source] | Earlier `RUNNING_LOW` report unexplained | Reproduce | Compare on a fresh process, then align the level | same |
| HarmonyOS U1: the demo may attach the window too late (demo only) | Not seen in the recorded run | Check | Order the window load and attach | [unverified](../../learn-codebase/learn-codebase-2026-11-29-mac/03-unverified.md) |
| Android U2: `LifecycleRegistry.of` scans every registry | Changed 2026-12-25: measured first, now looks only at its own owner; measured after the change on JVM 17 and on an emulator (ART) ([Test-Handoff.md, "Windows results, 2026-12-25"](../../Test-Handoff.md#windows-results-2026-12-25-1493bd54244611c5be875559d6e9343da373a588)) | Measured again; the emulator lacks the first call after a mass collection and the creation of a registry | - | same |
| Documents: score text says 41 rows / 205 cells, tables may have 42 rows | **Fixed 2026-12-09:** recounted 43 rows, 215 cells (19 `N/A`, no `TODO`); text and progress row 12 updated. Before: None documented | Recount | Fix the text | [Cross-Platform-API.md](../../Cross-Platform-API.md) |
| Objective-C: old headers and `CYLDeallocSelfCallback`, `CYLDeallocExecutorBlock` unavailable; cancel returns YES only if removed | Accepted change in the Swift port. **Documented 2026-12-09** in [Usage-iOS.md](../../Usage-iOS.md) (headers and types were there; the cancel return value is added, compared with tag 1.3.0) | None | Document for upgraders | [Usage-iOS.md](../../Usage-iOS.md) |

### Limits by design (documented, no fix planned)

- Teardown blocks cannot be cancelled once teardown has started (F1).
- A block that captures its owner leaks on Android (F7).
- React Native: an unstable `navigation` or `safeAreaInsets` value remounts and runs teardown blocks (F11). Appear events need a navigation object; Android memory warnings need host forwarding.
- A view inside a system bar gets `didEnterScreen` only on window moves; call `cylRefreshScreenState()`.
- Non-content scroll views need `cylObserveScrolling(of:)`. UIKit overrides that skip `super` never reach the hooks.
- Flutter: `end` timing is manual only; tab switches inside one route fire no appear; repeated memory warnings per trim are engine behaviour (won't fix).
- HarmonyOS: appear events fire back to back; `viewWillTransition` needs a forwarded `onAreaChange`.
- Mini Program: no layout events; blocks added in `onLoad` miss load events; component lifetimes are not wrapped.
- Android: the stock binding gives configuration, memory and layout events to Activities only; the host installs the binding in `Application`.
- SwiftPM: a cold checkout downloads far more than the library's size; old pull-request refs cannot be purged ([SPM-Support.md](../../SPM-Support.md)).

## 6. Major risks

- `master` is red and unprotected.
- Dependencies of the Example come from repositories outside this one; trunk being read-only already broke CI once.
- No real-device evidence on any platform.
- The release workflow has never been proven end to end.
- The learn-codebase notes behind several bugs above are not reviewed by the maintainer.

## 7. Undecided questions (owner)

| Question | Note |
| :-- | :-- |
| Merge #55 and release 1.4.1? | Needed to make `master` green. **Done 2026-12-05:** merged, tagged, released |
| Main repository URL or mirror URL for dependents? | Documents disagree. **Decided:** the mirror (owner, 2026-12-03); both dependents use it, and the documents agree since PR #69 (2026-12-09) |
| Keep a 2.0.0 plan? | 1.4.0 already carried a breaking removal |
| Which checks are required; protect `master`? | Unprotected on 2026-12-04 |
| Port the two screen-focus events? | Today N/A in the table. **Done 2026-12-05** (pull request 57), host tests on every port |
| Re-evaluate system-owned views after navigation transitions? | Earlier advice: not yet |
| Delete merged and superseded branches? | Review section 3 first |
| Ask CollectionViewClassifyMenu for a per-tag glass API? | May be superseded: the pinned version already has per-tag glass (see `instructions.md`). **Superseded 2026-12-05:** the owner chose the library's default Liquid Glass |
| Full-screen launch picture on Android and HarmonyOS? | Needs new in-app splash code; not added |
| Images or a resource bundle in a published package? | Needs owner approval |

## 8. Owner-only items to hand over

- [ ] TODO Merge, tag, release and publishing rights; who now answers the `ask-owner` items of [AGENTS.md](../../../AGENTS.md).
- [ ] TODO The account behind the repository secret `SWIFT_MIRROR_TOKEN`, and push access to the mirror repository.
- [ ] TODO CocoaPods trunk ownership (publishing is read-only).
- [ ] TODO Push access to the image repository <https://github.com/ChenYilong/ChenYilong>.
- [ ] TODO The WeChat Mini Program AppID (see the `example` rule in AGENTS.md; never commit or print it) and a logged-in WeChat DevTools.
- [ ] TODO The gradient colors that only the owner's Mac provides (written values are in `instructions.md`).
- [ ] TODO The owner's notes vault `Context` folder that the `ask-owner` rule mentions.

## 9. Traps

- **History was rewritten on 2026-12-02** to move images out. Re-clone, or move unpushed work with `git rebase --onto`. Never merge a branch with the old history: it brings the images back. On the Windows machine some old local branches are pre-rewrite copies; do not push them. One of them holds a first version of the launch-picture commit, superseded by what is on `master`.
- **No images under `docs/`.** Screenshots go to `CYLDeallocBlockExecutor/docs/assets` in the image repository.
- Git runs over HTTP/1.1 (`git -c http.version=HTTP/1.1 …`); read `.agents/skills/cyl-git/SKILL.md` first.
- Check that `MiniProgram/example/project.config.json` says `touristappid` before every commit.
- Android 12+ draws a layer-list splash icon larger than declared and clips it to a circle (seen on API 37).
- HarmonyOS scripts: `hdc shell param get` returns a trailing space; `hdc install` needs a native Windows path.
- Never commit `._*` files. No force-push, no stash.
- Parts of the [November handoff](../20261104/Next-Merge-Open-PRs-Release-1.4.0-Run-Mini-Program-DevTools.md) are outdated: its merge chain and 1.4.0 release are done, the Mini Program has run in DevTools, and the Windows free-RAM section exists.
