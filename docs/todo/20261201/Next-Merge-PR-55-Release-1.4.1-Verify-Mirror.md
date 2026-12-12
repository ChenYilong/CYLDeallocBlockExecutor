# Handoff: your next focus is to get PR #55 green and merged, then release and verify 1.4.1

Written 2026-12-04 (week 1 of December) for the next developer of CYLDeallocBlockExecutor.

Folder rule: `docs/todo/<year><month><week of month>`, week = `ceil(day / 7)`, so `20261201` is December 2026, week 1.
This week's folder holds **one file only**: append to this file, do not add another one. Earlier handoff: [20261104](../20261104/Next-Merge-Open-PRs-Release-1.4.0-Run-Mini-Program-DevTools.md).

## 1. Do these first

1. Read [instructions.md](../../../instructions.md) and [AGENTS.md](../../../AGENTS.md) (tags `ci-cd`, `ask-owner`, `git`, `example`, `assets`).
2. Get every check green on the head of [PR #55](https://github.com/ChenYilong/CYLDeallocBlockExecutor/pull/55).
3. Ask the owner to merge #55 (merge commit, never `--admin`). **Done 2026-12-05** (merge commit `0cd5f33`, tag `1.4.1`).
4. Ask the owner to tag `1.4.1` on the merge commit; push only that tag ([Release.md](../../Release.md)). Do not run `release.sh publish` while the Release workflow runs. **Done 2026-12-05** (merge commit `0cd5f33`, tag `1.4.1`).
5. Verify the GitHub Release, the tag and Release of the [mirror](https://github.com/ChenYilong/CYLDeallocBlockExecutor-Swift), and `sh scripts/release.sh verify-spm 1.4.1`. **Done 2026-12-05** (merge commit `0cd5f33`, tag `1.4.1`).

## 2. Current state

- Code head when written: `0bc1b8e` on `release/1.4.1`; the commit that adds this file is documents only.
- Last fully green CI: `3ee8634`, [run 47251728054](https://github.com/ChenYilong/CYLDeallocBlockExecutor/actions/runs/47251728054). On `0bc1b8e` the Linux jobs and SonarCloud passed; the six macOS jobs had not finished.
- Released: 1.4.0 (2026-12-02). 1.4.1 (in #55) has the same library sources; it tests the release path.
- CocoaPods trunk is read-only since 2026-12-02 and stays at 1.4.0. Later CocoaPods users take a git tag.
- SwiftPM mirror: [CYLDeallocBlockExecutor-Swift](https://github.com/ChenYilong/CYLDeallocBlockExecutor-Swift); the Release workflow uses the secret `SWIFT_MIRROR_TOKEN` (name only; the owner holds it).
- Example dependencies: this library through the link `.example-packages/`; `CYLTabBarController-Swift` from 1.100.2; `CollectionViewClassifyMenu-Swift` from 1.0.1.
- Tab bar mirror 1.100.3 is planned and not published (adds `SVGA` and `PAG` traits, off by default).
- Open GitHub issues: none.

## 3. Scores

Advisor estimate of 2026-12-04 from repository and CI state; no new test run for this score.

**Distance to the release standard: 47 / 100.** 57 once CI is green on the final head; 87 after the owner's merge, tag and release verification.

| Item | Max | Now | Miss point |
| :-- | --: | --: | :-- |
| CI green on the final head of #55 | 20 | 10 | macOS jobs have not run on the flutter-action pin and the `Tests/` changes |
| #55 merged | 10 | 0 | Owner action |
| 1.4.1 tagged and Release workflow verified | 20 | 0 | The SwiftPM release path (GitHub Release, mirror, `verify-spm`) has never run on a tag |
| SwiftPM completeness | 15 | 14 | [94 / 100](../../SPM-Support.md): Carthage downloads, metadata, CocoaPods `:tag` consumer, folding a section again |
| Static analysis | 10 | 6 | PR gate passes. `master` still shows 207 open SonarCloud issues (22 vulnerabilities, 2 blockers), not triaged |
| Cross-platform | 10 | 9 | [Average 96.3](../../Cross-Platform-API.md) on 2026-11-30, not re-run; no real device |
| Repository hygiene and governance | 10 | 3 | `master` unprotected; many merged branches; committed `xcuserdata`; untracked `Package.resolved` |
| Handoff and documents | 5 | 5 | |
| **Total** | **100** | **47** | |

Platform effect scores (2026-11-30): iOS 89, Android 100, HarmonyOS 93, Flutter 100, React Native 99, Mini Program 97.

## 4. Open branches

Percentage = progress to "merged and verified". "review" = not measurable until its leftover commits are compared. Merged branches are listed too, so that nothing is hidden.

| Branch (GitHub) | Progress | TODO |
| :-- | --: | :-- |
| [release/1.4.1](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/release/1.4.1) ([PR #55](https://github.com/ChenYilong/CYLDeallocBlockExecutor/pull/55), the only open PR) | 80% | Get all macOS jobs green; owner merges with a merge commit; then tag 1.4.1. |
| [docs/spm-tabbar-1.100.2](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/docs/spm-tabbar-1.100.2) (PR #54, closed) | 100% | Every commit is in `release/1.4.1`. Delete after #55 merges, with the owner's OK. |
| [docs/effect-score-round-16](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/docs/effect-score-round-16) | review | 5 patches not found in the release branch (round 16 records, Mini Program typings). An earlier spot check found the typings in `master`. Compare, then delete with the owner's OK. |
| [feat/android-device-run](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/android-device-run) | review | 7 patches not found; several commit messages are pasted image notes. Review `65c8dde` (configuration change fix) before deleting. |
| [feat/android-device-scroll-fragment](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/android-device-scroll-fragment) | review | 9 patches not found; shares commits with the row above. Review them together. |
| [feat/lifecycle-callbacks-android](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/lifecycle-callbacks-android) | 0% | Old first design. **Never merge**: its lower-case `android/` collides with `Android/` on case-insensitive disks. Delete with the owner's OK. |
| [wip/harmony-har-miniprogram-wrappers](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/wip/harmony-har-miniprogram-wrappers) (PR #32, closed) | 0% | Old work in progress, largely superseded. Only `wrap.js` may be worth porting. Do not merge. |
| [chore/unpinned-example-pods](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/chore/unpinned-example-pods) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [ci/docs-only-pr-base](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/ci/docs-only-pr-base) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [ci/documents-only-cvcm](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/ci/documents-only-cvcm) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [ci/keep-macos-jobs](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/ci/keep-macos-jobs) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [claude/objc-to-swift-2qi4q6](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/claude/objc-to-swift-2qi4q6) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [code/guards-and-crash-capture](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/code/guards-and-crash-capture) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [code/rn-android-memory](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/code/rn-android-memory) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [docs/assets-links](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/docs/assets-links) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [docs/example-miniprogram-appid](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/docs/example-miniprogram-appid) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [docs/file-scope-advisor](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/docs/file-scope-advisor) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [docs/git-http11-rule](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/docs/git-http11-rule) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [docs/learn-codebase-notes](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/docs/learn-codebase-notes) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [docs/pr36-post-merge](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/docs/pr36-post-merge) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [docs/test-handoff](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/docs/test-handoff) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [feat/did-become-active-on-screen](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/did-become-active-on-screen) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [feat/example-liquid-glass](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/example-liquid-glass) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [feat/example-taglist](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/example-taglist) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [feat/flutter-example-device-run](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/flutter-example-device-run) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [feat/harmonyos-device-scroll](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/harmonyos-device-scroll) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [feat/l1-l5-generic-events](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/l1-l5-generic-events) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [feat/lifecycle-callbacks](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/lifecycle-callbacks) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [feat/miniprogram-devtools-example](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/miniprogram-devtools-example) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [feat/react-native-example-device-run](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/react-native-example-device-run) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [feat/release-script](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/release-script) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [feat/screen-focus-events](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/screen-focus-events) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [feat/swift-mirror-sync](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/feat/swift-mirror-sync) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [fix/flaky-lifecycle-tests](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/fix/flaky-lifecycle-tests) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [fix/learn-codebase-findings](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/fix/learn-codebase-findings) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [fix/miniprogram-no-optional-call](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/fix/miniprogram-no-optional-call) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [fix/objc-compat](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/fix/objc-compat) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [fix/observe-visible-scroll-views](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/fix/observe-visible-scroll-views) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [fix/scroll-end-after-flick](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/fix/scroll-end-after-flick) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [integration/round-17](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/integration/round-17) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [integration/round-18](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/integration/round-18) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [test/miniprogram-devtools-windows](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/test/miniprogram-devtools-windows) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [test/round19-windows-results](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/test/round19-windows-results) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [win/free-ram-scripts](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/win/free-ram-scripts) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [win/launch-picture-nonios](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/win/launch-picture-nonios) | 100% | Fully merged into `master`. Delete only with the owner's OK. |
| [wip/flutter-excludes-rn-lockfile](https://github.com/ChenYilong/CYLDeallocBlockExecutor/tree/wip/flutter-excludes-rn-lockfile) | 100% | Fully merged into `master`. Delete only with the owner's OK. |

## 5. All TODOs

### Release

- [x] CI green on the head; if no run appears, check githubstatus, then run `ci.yml` by hand. Done: 1.4.1 was released on a green head; `master` CI run 48042247842 is green (2026-12-09).
- [x] Merge #55 (owner). Tag 1.4.1 (owner). Verify as in section 1. Done 2026-12-05.
- [x] After the release, update the consumers' pins where they use commits ([Merge-Readiness-PR36.md](../../Merge-Readiness-PR36.md) §12). Done: CYLTabBarController 1.101.1 and CYLSearchViewController `master` require `CYLDeallocBlockExecutor-Swift` `from: "1.4.0"`, not a commit (checked 2026-12-09).

### CI and quality

- [x] Re-read SonarCloud on `master` after the merge and triage what is left (vulnerabilities first). Keep the deprecated `cyl_` shims: accept their naming issues. Done 2026-12-09: see "SonarCloud triage" at the end of this file.
- [ ] Protect `master` and choose required checks (owner).

### SwiftPM

- [x] Fold the expanded tag section again on a simulator (not tested). Done 2026-12-05: Liquid Glass and flat fold back to three rows ([SPM-Support.md](../../SPM-Support.md), "macOS checks on the Example split").
- [x] Test a CocoaPods consumer with `:git` and `:tag`. Done: `:tag => '1.4.0'` built on 2026-12-05 ([SPM-Support.md](../../SPM-Support.md)); an Objective-C app with `:tag => '1.5.2'` ran on 2026-12-09 (ran on an own iOS 17.5 simulator: the screen turned green, so the dealloc block ran; on iOS 27.2 the test app does not start ("UIScene life cycle is required"), a defect of the test app, not of the library).
- [x] Decide on the Carthage download cost (bug table). Done 2026-12-06 (owner's option A): the Example project moved to a hidden folder, so Carthage resolves no Swift packages; CI checks it (job `Carthage`, step "Carthage downloaded no Swift packages").
- [x] When tab bar mirror 1.100.3 is published, check product names, default trait and flat design sources. Done 2026-12-06 at 1.100.5: default trait `Lottie`, flat design sources in the `CYLTabBarController` target.

### Platforms (from the [2026-11-26 handoff](../20261104/Next-Merge-Open-PRs-Release-1.4.0-Run-Mini-Program-DevTools.md); not rechecked on 2026-12-04 unless said)

- [x] Merge chain #27 to #30 and PR #36: merged. 1.4.0: released. #31 merged, #32 closed. Mini Program DevTools run: 11 / 11 on 2026-11-27.
- [ ] Real-device runs on every platform.
- [ ] HarmonyOS: system delivery of the memory level (DevEco Profiler); arm64 emulator.
- [ ] iOS: Rive with Loop ON, badge pause, React Native iOS memory warning, round 19 iOS rows.
- [x] The events `appDidBecomeActiveOnScreen` and `didTouchOutside` exist on iOS only (see decisions). Done 2026-12-05: ported to the five ports (pull request 57), with host tests; device runs UNVERIFIED.
- [x] Per-tag system glass and the fold control request to CollectionViewClassifyMenu: not sent. The fold control is now the library default; check whether the request is still needed. Not needed: the owner chose the default Liquid Glass for the Example (2026-12-05).
- [x] Mini Program round 19 row 8 (gap M11): the fix belongs in CYLTabBarController. Done in CYLTabBarController 1.100.5: its wrapper forwards theme, resize and memory warning ([1.100.6 requests](../20261206/CYLTabBarController-1.100.6-Requests.md)). Read in the source, not run in WeChat DevTools: UNVERIFIED.
- [x] Free-RAM: Windows section of [Free-RAM.md](../../Free-RAM.md); one real run of the macOS scripts. Done: the Windows chapter exists; macOS ran for real 2026-12-08 (PR #66, PR #68).
- [ ] Open the app screens below iOS 26 again after the SwiftPM change (last runs: iOS 17.5 on 2026-11-30; iOS 15, 16, 18 never).

### Hygiene

- [ ] `CYLTabBarControllerTestDemo/` commits two users' `xcuserdata`; it was only resolved with SwiftPM, never built (sources reported missing). Remove or repair (owner decides).
  - 2026-12-06: repaired (Swift sources in the project, scene life cycle); it builds and launches to the login screen on the iOS 27.2 simulator. The committed `xcuserdata` is kept (owner decides).
- [x] The Example's `Package.resolved` is committed (owner, 2026-12-04, see section 12).
- [ ] Delete merged and superseded branches after the review in section 4 (owner).

### Old task-log entries

Many `TODO` headings in [Lifecycle-Callbacks.md](../../Lifecycle-Callbacks.md) keep that word although their status line says DONE. Still unclear there: "Merge #33 when green" (status TODO, likely superseded by PR #36); "continue fixing the open TODOs" and "run the Mini Program in WeChat DevTools and check F9 and F10" (2026-11-29, no status line found at the top); the sub-entries of 2026-11-22 to 11-29 near the start (not rechecked).

## 6. Bugs and defects

| Bug | Why not fixed | Fix plan | Approach | Docs |
| :-- | :-- | :-- | :-- | :-- |
| Carthage build of a plain checkout also downloads the Example's packages (111 MB) | The fix is not proven | Try moving the Example into its own `.xcodeproj` | Fresh clone, `carthage build`, measure `SourcePackages` | [SPM-Support.md](../../SPM-Support.md) |
| Documents-only decision: after a PR is green, new code on the base branch is not seen by a later documents-only push | Known limit, accepted; the run on the base branch tests it after the merge | None planned | Update the PR branch to force a full run | [ci-cd.md](../../instructions/ci-cd.md) |
| SonarCloud: 207 open issues on `master`, 22 of them vulnerabilities | SonarCloud was connected today; only the PR's new code was fixed | Triage after the merge | Pin actions to SHAs, then shell findings, then Swift | [dashboard](https://sonarcloud.io/project/overview?id=ChenYilong_CYLDeallocBlockExecutor) |
| Objective-C 1.3.0 headers and the types `CYLDeallocSelfCallback`, `CYLDeallocExecutorBlock` are not provided in the Swift version | Not restored; the four selectors and the constant were | Owner decides: shim or document only (documented now) | `@import`, write block types directly | [Usage-iOS.md](../../Usage-iOS.md) |
| Upstream: `CYL_FLATDESIGN_AVAILABLE` is 0 for Objective-C SwiftPM users of the tab bar | Fix (`260adb697`, tab bar repository) not published, as its session reported | Take mirror 1.100.3 when published | Not verified here | [SPM-Support.md](../../SPM-Support.md) |
| Upstream: SVGA demo does not animate under SwiftPM | The mirror lacks the SVGAPlayer dependency; handled by the tab bar project | Default-off `SVGA` trait | Wait for the mirror release | tab bar repository |
| Example dependencies use `from:`, so a new upstream release can change the build | Owner wants versions, not pins | Decide whether to commit `Package.resolved` | Commit the file | [AGENTS.md](../../../AGENTS.md) |
| HarmonyOS: system memory level delivery unverified | DevEco Profiler is GUI only | Manual Profiler run | Look for `didReceiveMemoryWarning` in `hilog` | [Cross-Platform-API.md](../../Cross-Platform-API.md) |
| React Native iOS: memory warning unverified | The Mac ran simulators headless | Run with a device or Simulator app | Simulate Memory Warning, read the log | [Cross-Platform-API.md](../../Cross-Platform-API.md) |
| Rive label stayed at `cyl.animation.didStart` | Judged a test-method artifact, not confirmed | Rerun with Loop ON | Expect pause and resume events | [Cross-Platform-API.md](../../Cross-Platform-API.md) |
| Flutter `pushReplacement` fix not re-run on a device after the fix | Status after 2026-11-26 not rechecked | Next Android pass | Check disappear events before teardown | [Cross-Platform-API.md](../../Cross-Platform-API.md) |
| A view inside a system bar gets `didEnterScreen` only at window moves | By design: no KVO on system views; call `cylRefreshScreenState()` | Undecided | Re-evaluate after navigation transitions, test first | [Lifecycle-Callbacks.md](../../Lifecycle-Callbacks.md) |
| Flutter on Android: repeated `didReceiveMemoryWarning` for one trim | Won't fix: engine behaviour | None | None | [Test-Handoff.md](../../Test-Handoff.md) |
| Fixed: Xcode 26.6 "Multiple commands produce" | Fixed in `3ee8634` | | App target renamed to `CYLDeallocBlockExecutor-App` | [AGENTS.md](../../../AGENTS.md) |

## 7. Major risks

1. The new release path has never run on a real tag.
2. `master` is unprotected.
3. No evidence from a real device on any platform.
4. macOS CI runners queue for a long time; each push of a branch without a green run starts the full matrix again.
5. Local Xcode (27.2) is newer than CI (26.6): a green local build does not prove CI.
6. The Example depends on two other repositories' mirrors.

## 8. Undecided questions (owner)

| Question | Notes |
| :-- | :-- |
| Version line: 1.x or 2.0.0? | [Merge-Readiness-PR36.md](../../Merge-Readiness-PR36.md) §12 records 2.0.0 as confirmed on 2026-12-01, but 1.4.0 shipped on 12-02 and 1.4.1 is in progress. No later decision about 2.0.0 was found |
| Protect `master`, which required checks? | |
| Delete merged and superseded branches? | |
| Commit `Package.resolved`? | |
| Accept the Carthage download or split the Example project? | |
| Keep or remove `CYLTabBarControllerTestDemo`? | |
| Port the two new events to the other five platforms? | |
| Re-evaluate system-owned views after navigation transitions? | Earlier advice: not yet |
| Which Free-RAM helper stays? | |
| Ask CollectionViewClassifyMenu for a per-tag glass API? | |

## 9. Only the owner decides

Merging into `master`, tags, releases, publishing, force pushes, deleting branches or data, secrets, permissions and hook settings (`ask-owner` in [AGENTS.md](../../../AGENTS.md)).

## 10. Only on the previous Mac (copy before it is reassigned)

- Git-ignored notes and patches under `docs/todo/20261104/04/memory/` and `docs/todo/20261104/05/memory/tmp-patches/` (mostly for other repositories). They are not on GitHub.
- Temporary clones and worktrees under `/tmp/xpr` do not survive a reboot.

## 11. Environment and traps

- Git: use `-c http.version=HTTP/1.1` ([cyl-git](../../../.agents/skills/cyl-git/SKILL.md)).
- The disk is exFAT: build in clones elsewhere; never commit `._*` files.
- Simulators: use your own UDID, never `simctl shutdown all` ([cyl-simulator-run](../../../.agents/skills/cyl-simulator-run/SKILL.md)).
- CI: after each push cancel superseded runs, never the head's; never add a skip marker ([cyl-ci-wait](../../../.agents/skills/cyl-ci-wait/SKILL.md)). Local run: `bash Tests/run-local-ci.sh <sha>`.
- Screenshots go to the image repository, not here.
- Mini Program and Windows emulator runs belong to a Windows machine.
- English only; log each task in `docs/` before starting it; Commitizen commits.

## 12. Update 2026-12-04: all local work committed

Owner: commit everything uncommitted, put it in the pull request with this handoff, and mark the TODOs.

- [x] The only uncommitted file of this repository, the Example's `Package.resolved` (ClassifyMenu 1.0.1, tab bar mirror 1.100.2), is committed. This closes the `Package.resolved` question of sections 3, 6 and 8. The Example now builds the recorded versions until the file is updated.
- [x] Pull request [#55](https://github.com/ChenYilong/CYLDeallocBlockExecutor/pull/55) carries this document and a TODO list.
- [ ] Previous Mac only: some local branches still hold the commits from before the history rewrite of 2026-12-02. **Do not push them** (that would bring the removed images back). By commit subject, one commit has no counterpart on the remote: "docs: add the macOS learn-codebase notes of f935876". Copy its files by hand if they are wanted.


## Update 2026-12-04 (later): Linux session

- Android M3 (`Android/scripts/gradle.sh`) and Flutter M1 / M2 are fixed in source, not run; see the task log in `docs/Lifecycle-Callbacks.md`. TODO run `flutter test` in `Flutter/` and add the M1 / M2 test.
- TODO (blocked): the five-library Android Kotlin merge task; blockers are in the same task log.

## SonarCloud triage (2026-12-09)

Read through the public API (`api/issues/search`, project `ChenYilong_CYLDeallocBlockExecutor`, analysis of 2026-12-08): 283 open issues, 0 bugs, 18 vulnerabilities, 265 code smells, 0 security hotspots. Most code smells are in `scripts/free-ram` (102; `shell:S7688` "use `[[`" is the largest rule with 83).

| Vulnerability | Count | Decision |
| :-- | --: | :-- |
| `javascript:S5852` regular expression with exponential backtracking, `Tests/check-no-dependencies.mjs` | 1 | **Fixed 2026-12-09:** the pubspec section is read line by line. The check passes; a planted `http:` dependency still fails it |
| `githubactions:S7637` unpinned action, `publish-platforms.yml` (`dart-lang/setup-dart@v1`) | 1 | **Fixed 2026-12-09:** pinned to `2286a0c0` (v1.8.2, the commit `v1` points to) |
| `jssecurity:S5144`, `S5145`, `S5146`, `S6109` in `MiniProgram/example/no-happy-eyeballs-proxy.mjs` | 5 | Accepted, not changed: a local forward proxy for WeChat DevTools that listens on 127.0.0.1 only; forwarding any target is its job. An allowlist could break DevTools, and it cannot be tested here (owner's Windows tool). Mark "Safe" in SonarCloud (owner's login) |
| `kotlin:S7204` no obfuscation, `xml:S5332` clear-text traffic, `xml:S6358` backup, in the Android and Flutter examples and the binding's debug manifest | 8 | Accepted: examples and a debug manifest, never published. The Flutter example's store-build TODO (application ID, signing) stays open |
| `text:S8569` no Gradle lock file (`Android/build.gradle.kts`, React Native example) | 2 | Open, owner decision: lock files change how dependencies are updated |
| `githubactions:S8550` `flutter pub get` without a lock file, `ci.yml` | 1 | Accepted: a Dart package does not commit `pubspec.lock` (Dart convention) |

Code smells were not triaged one by one. The deprecated `cyl_` shims keep their naming issues (`swift:S100`, 6), as decided.

