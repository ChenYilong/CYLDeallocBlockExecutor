# Merge readiness: PR #36 into `master`

Assessed 2026-11-30. Branch `docs/learn-codebase-notes`, code and docs as of `d59833d`; `master` is `7466fd8`. The review was done with the advisor model. Scores are estimates, not measurements.

## 1. Verdict

**Update 2026-11-30, after the merge:** PR #36 is merged and CI on `master` passed. The score is **95 / 100**. **Do not run the 1.4.0 release commands of section 10.3 as written.** See [section 12](#12-after-the-merge-2026-11-30).

**Not ready to merge. Estimated score: 40 / 100.** 30 of the missing points are CI, which has not finished on the consolidated branch. With CI green and nothing else changed, the score would be about 70, still under the threshold of 90.

Two gates are open: CI (G1) and the cylbadge decision (G2).

Nothing enforces these gates: GitHub reports `master` as **not protected**, so the merge button works today.

**Update 2026-11-30:** after the repair steps the estimate is **54 / 100**, and **84 / 100** once CI passes on the pushed head. Still not ready. See [section 8](#8-re-score-after-the-repair-steps-2026-11-30). Sections 1 to 7 are the first assessment.

**Update 2026-11-30, after the owner's decisions:** the repin is done and gate G2 is closed. The estimate is **65 / 100**, and **95 / 100** once CI passes on the head. See [section 9](#9-owner-decisions-and-the-repin-2026-11-30).

**Update 2026-11-30, merge preparation:** the later commits from another session are now checked. The estimate stays **65 / 100**, and **95 / 100** once CI passes on the head. See [section 10](#10-merge-preparation-2026-11-30).

**Update 2026-11-30, launch screens:** the three iOS launch screens now show one picture. The estimate stays **65 / 100**, and **95 / 100** once CI passes on the head. See [section 11](#11-unified-launch-screens-2026-11-30).

**Update 2026-11-30, merged:** all 9 checks passed on `0796a54`, and PR #36 was merged into `master` as `6cee091`: **95 / 100**. 1.4.0 is not tagged or published; the Objective-C API of 1.3.0 was missing at that commit; PR #38 (merged as `d6f4fa9`) restores its methods and constant.

## 2. cylbadge repin

**Rule, as relayed to this repository** (task log, "repin cylbadge"): a repository that depends on or vendors CYLTabBarController code, or draws its own badges, pins `cylbadge` and its required dependencies at CYLTabBarController `e7bb672ede94742794ad52b208f812d6befbbb7f` (branch `feat/harmony-animated-item-engines`, PR #824) and uses nothing else for badges. Otherwise it answers N/A.

**Status on this branch: not done, and the earlier "N/A" no longer covers it.** That answer was checked on `9011d0b`, where the root `Podfile` did not exist. PR #28 is now merged into this branch, so the branch depends on CYLTabBarController. The same record says an iOS pin move belongs to the Mac session; it has not been made.

| Place | Current state | Meets the rule? |
|:--|:--|:--|
| Root `Podfile` (Example app only) | `CYLTabBarController` and `CYLAnimatedItem` at `dea0951e` | No |
| `Podfile.lock` | pulls `CYLTabBarController/CYLBadgeView` through `Core`; its Podfile checksum matches the `Podfile` | No |
| `CYLTabBarControllerTestDemo/Podfile` | `960dc211`; its comment calls this the latest upstream commit, which is out of date. CI does not build it. A search found no badge use | Undecided |
| `CYLDeallocBlockExecutor.podspec`, `Package.swift` | no dependency on CYLTabBarController; unchanged from `master` | Not affected |
| Library badge drawing | the record found none | Not affected |
| Badge event names | five `cyl.badge.*` constants on six platforms. The record compared them with `cylbadge` at `e7bb672e` on **HarmonyOS only** | Partly checked |

**Impact.** Users of this library are not affected either way: the dependency belongs to the Example app. The risk is that the Example builds against a badge implementation other than the one the owner asked for.

**Constraints on a repin**

1. On iOS `cylbadge` cannot move alone. `CYLBadgeView` is a subspec of the `CYLTabBarController` pod, and the `Podfile` gives its sibling pod `CYLAnimatedItem` the same commit. Move both, run `pod install`, commit `Podfile.lock`.
2. `e7bb672e` belongs to PR #824, which was open on 2026-11-30 (head then `c3689cec`). Whether `e7bb672e` is still in that branch was not checked. A pin on an unmerged branch can stop resolving if the branch is rewritten and deleted. Prefer the merged commit or a tag.
3. Windows runs on 2026-11-30 used a CYLTabBarController fix, `8c68e4fe` (Android `animationsPaused`). Whether the chosen target contains it was not checked.

**Two ways to close G2**

- **A. Repin (recommended once #824 is merged).** Move the two Example pods to the merged commit that contains `e7bb672e`.
- **B. Owner sign-off.** The owner records that the Example-only dependency is exempt, or that the repin follows in a later PR. Write the decision, the date and the reason in the task log.

**Not checked, needs authorization.** The `file-scope` rule in `AGENTS.md` limits reading to this repository, so the CYLTabBarController source was not compared. Only the state of PR #824 was queried. After the owner approves, this lists what changes between the two pins:

```bash
gh api repos/ChenYilong/CYLTabBarController/compare/dea0951e5b26ee09e6d39a67318921fd18d44fe4...e7bb672ede94742794ad52b208f812d6befbbb7f \
  --jq '.status, .ahead_by, .behind_by, (.files[].filename)'
```

## 3. Gates

Every gate must pass. A high score does not replace a gate.

| Gate | Requirement | How to verify | Result |
|:--|:--|:--|:--|
| G1 | All CI checks pass on the exact commit being merged | `gh pr checks 36` | **Open.** No result for the consolidated code. Runs for `835cb48` and `80a7d8a` were cancelled; `d59833d` was pending. Every push starts a new run |
| G2 | cylbadge: repinned, or an owner sign-off is recorded | section 2 | **Open** |
| G3 | No credentials or private data in what reaches `master` | scan of added lines | Pass, within the scan's limits (below) |
| G4 | Pinned commit `eab21d1` stays reachable | `git merge-base --is-ancestor eab21d1 HEAD` | Pass |
| G5 | No conflict markers; mergeable | `git grep -nE '^(<<<<<<< \|>>>>>>> )'`; `gh pr view 36 --json mergeable` | Pass (`MERGEABLE` at `835cb48`; read again before merging) |

G3 limits: pattern search for user-folder paths, volume paths, gmail and 163 addresses, Mini Program app IDs and device UUIDs. It found only the commit-author 163 address that `instructions.md`, the podspec and docs already publish. Added lines in project and lock files showed no development team, local path or gmail address. This is not a full secret scan.

## 4. Scoring standard

**Merge threshold: all gates pass and the score is at least 90.**

| Item | Max | Full marks when | Now | Why |
|:--|--:|:--|--:|:--|
| CI on the final head | 30 | every check passes; no partial credit while pending | 0 | no finished run |
| Dependency and cylbadge pins | 20 | pins follow the rule or have a signed exemption; comments are true | 8 | library manifests clean and lock consistent; repin and TestDemo open |
| Docs and task log | 15 | no stale or contradicting status | 9 | gaps M5, M6, M8 |
| Public repository hygiene | 10 | full secret scan clean | 9 | pattern scan only |
| Version and release | 10 | podspec version, tag and consumer requirement agree | 5 | podspec 1.4.0, newest tag 1.3.0 |
| Unverified changes carried in | 10 | each one verified, or removed | 4 | gaps M4, M5, M7 |
| History and merge method | 5 | merge commit, source branches kept | 5 | history is ready; the method is checked at merge time |
| **Total** | **100** | | **40** | |

## 5. Acceptance criteria

The merge is accepted when all of these are true:

1. `gh pr checks 36` shows 9 of 9 passing for the commit that is merged. The nine are: shellcheck, SPM + Example build, Carthage, pod lib lint, Lifecycle tests (debug), Lifecycle tests (release), Node suites (React Native, HarmonyOS, Mini Program), Android (core and binding) and Flutter (analyze and test). If `ci.yml` changes the job list, every listed job passes.
2. The CI Example step (`pod install`, then the workspace build) passes with the final pins.
3. `Podfile`, `Podfile.lock` and the pin comments agree, and G2 is closed.
4. `eab21d1` is an ancestor of the merged head.
5. The PR is merged with a merge commit. No squash, no rebase. No source branch is deleted before consumers re-pin.
6. After the merge, the CI run on `master` passes.

## 6. Gaps and fixes

| ID | Priority | Gap | Suggested fix |
|:--|:--|:--|:--|
| M1 | Blocker | No finished CI on the consolidated code | Stop pushing, wait for the run, fix any failure |
| M2 | Blocker | cylbadge repin not done; the "N/A" is outdated | Section 2, option A or B |
| M3 | High | Badge event names compared on HarmonyOS only | Compare the other five platforms after authorization |
| M4 | Medium | `ReactNative/example/yarn.lock` (PR #31) was saved without a `yarn install` check | Run `yarn install --immutable` (Yarn 2 or later) or `--frozen-lockfile` (Yarn 1) in that folder, or drop the file |
| M5 | Medium | The learn-codebase notes are marked not reviewed and describe `505d187` and `f935876`; PR #35 fixed some of their findings | Add a header saying which findings are fixed, or review them |
| M6 | Medium | Platform scores disagree: Mini Program is 96 in one record and 97 in another. Later Windows estimates give Android, Flutter and React Native 100, on emulators only; Android needs scratch host changes. No single table | Publish one table with the conditions |
| M7 | Medium | After consolidation only the Node suites ran locally and the iOS sources and tests compiled. iOS tests, Android, Flutter and `pod lib lint` depend on CI. No real device on any platform | G1 covers CI; record the device gap as accepted or test a device |
| M8 | Low | Stale text: the handoff document's merge order (section 0) and some task-log `Status` lines | Append dated updates; do not delete old text |
| M9 | High (release) | Podspec says 1.4.0 and consumers require `~> 1.4`, but the newest tag is 1.3.0 | Tag after the merge, with the owner's permission |
| M10 | Owner decision | `.claude/settings.json` would ship to public `master`. It runs `/usr/bin/python3` before file and shell tools for anyone using Claude Code here. It is not a security boundary, and the path does not exist on stock Windows | Keep and document it, or move it to local settings |
| M11 | Known, not a merge blocker | Mini Program round 19 row 8 did not pass: the CYLTabBarController wrapper does not forward three events, and its vendored copy lacks `b792f24` | Fix in CYLTabBarController, then run DevTools |

`master` has no branch protection. Consider requiring the CI checks.

## 7. Steps to merge

Points show the estimated score gain.

| # | Step | Done when | Gap | Points |
|--:|:--|:--|:--|--:|
| 1 | Owner chooses repin (A) or exemption (B) | The decision is in the task log | M2 | with step 3 |
| 2 | Owner approves reading CYLTabBarController; run the compare command in section 2. Confirm the target contains `e7bb672e` and check `8c68e4fe` | The changed files and both ancestry answers are recorded | M2, M3 | — |
| 3 | For A: wait for #824 to merge; set the merged commit in `CYL_TAB_BAR` (it covers both pods); run `pod install`; build the workspace; commit `Podfile` and `Podfile.lock`. For B: record the sign-off | G2 closed; Example builds | M2 | +9 |
| 4 | `CYLTabBarControllerTestDemo/Podfile`: repin and build it, or record N/A; correct its comment | The comment is true | M2 | +3 |
| 5 | Compare the five `cyl.badge.*` names with the target on iOS, Android, Flutter, React Native and Mini Program | A five-row result is recorded | M3 | with step 3 |
| 6 | Check the React Native example lockfile | Install succeeds without rewriting the lockfile, or the file is removed | M4 | +2 |
| 7 | Mark fixed findings in the learn-codebase notes | Each header says what is outdated | M5 | +2 |
| 8 | Publish one score table; append updates to the handoff and stale status lines | No two current statements disagree | M6, M8 | +6 |
| 9 | Run a full secret scan over `origin/master..HEAD` (for example `gitleaks git --log-opts="origin/master..HEAD"`) | No finding, or each is resolved | G3 | +1 |
| 10 | Owner decides on the shipped hook and on the missing real-device evidence | Both decisions are logged | M7, M10 | +2 |
| 11 | Freeze the branch: tell the other sessions to stop pushing; `git fetch`. With the owner's permission, cancel stale queued runs (`gh run cancel <id>`): on 2026-11-30 these were `46315977164` (`249b2fb`, this branch) and the run for `9bf1e93` on the merged #37 branch. `ci.yml` now sets `cancel-in-progress: false` (from PR #34), so an older queued run on the same branch is not cancelled by a newer push and can run first; its result does not count for G1. Then wait for CI on the frozen head | 9 of 9 pass | M1 | +30 |
| 12 | Check G3 to G5 again on the frozen head; owner reviews the PR | All five gates pass | — | — |
| 13 | Merge with `gh pr merge 36 --merge` (owner, or with the owner's permission) | `master` has a merge commit; `eab21d1` is an ancestor of `master` | G4 | — |
| 14 | Watch CI on `master`; with permission, tag 1.4.0 and publish; tell consumers to re-pin | CI passes; the tag exists | M9 | +5 |

Steps 3 to 10 raise the score from 40 to 65. Step 11 raises it to 95, above the threshold. Step 14 comes after the merge: its 5 points are not needed to merge.

If #824 will stay open for long, use option B for this merge and repin in a follow-up PR.

## 8. Re-score after the repair steps (2026-11-30)

**Estimate: 54 / 100 now. 84 / 100 counts only when `gh pr checks 36` shows all 9 checks passing on the head that carries this section.** The real CI result is recorded as a comment on PR #36, because any further commit creates a new head. 84 is under the threshold of 90, and gate G2 stays open. **100 cannot be reached without owner decisions.**

### 8.1 cylbadge repin: option A was tried and does not build yet

| Step | Result |
|:--|:--|
| Compare `dea0951e...e7bb672e` | target is 350 commits ahead, 0 behind. The API returned 300 changed files, its limit, so the list is incomplete. At the target the badge code is in separate pods (`CYLBadge.podspec`, `CYLUtils.podspec`) |
| Target still on PR #824 | yes: the PR head `c3689cec` was 15 commits ahead of `e7bb672e`, 0 behind |
| Android fix `8c68e4fe` | **not** in the target: it is 11 commits after it. It is Android code; the iOS Example does not use it |
| `pod install` | resolves 6 pods with no `dea0951e` left, **when four pods use the target**: `CYLTabBarController`, `CYLAnimatedItem`, `CYLBadge`, `CYLUtils` |
| Example build (generic iOS Simulator, fresh DerivedData, no signing) | **fails.** CollectionViewClassifyMenu `59ce43cc`, `CYLTagButton.swift` lines 77 and 262, redeclares `isAnimationEngineAvailable`, which `CYLAnimatedItemView` declares at the target |
| Action | the root `Podfile`, `Podfile.lock` and project file were restored. Nothing about this repin was committed |

**Option A therefore also needs a ClassifyMenu move (call it A').** The CollectionViewClassifyMenu session reported on 2026-11-30 that commit `317247e1` (branch `feat/harmony`, not merged into its `master`) builds with CYLTabBarController `e7bb672e`: library build and analyze without warnings, and build-for-testing of its menu and example workspaces; no tests. That is its report: it was not verified here and was not applied, because moving that pin is an owner decision. Option B (a signed exemption) remains.

**Working recipe for A':** set `CYL_TAB_BAR` to the full target SHA, add `pod 'CYLBadge', CYL_TAB_BAR` and `pod 'CYLUtils', CYL_TAB_BAR`, move `CYL_CLASSIFY_MENU` to the approved commit, run `pod install`, build the Example workspace.

**TestDemo: N/A, its comment corrected.** With the four pods at the target and this checkout as `CYLDeallocBlockExecutor`, `pod install` succeeded in a copy, but the build cannot succeed: the project file references four Objective-C `.m` files that the repository does not hold (it has Swift files; `master` is the same). Its first build also stopped on the project's iOS 9.3 deployment target.

### 8.2 Badge event names at `e7bb672e`

| Platform | Result |
|:--|:--|
| iOS | all five `cyl.badge.*` event names are in the pod sources that `pod install` downloaded at the target (the search covered all of them; other `cyl.badge.*` strings there are animation identifiers) |
| Android | `CYLBadgeEvents.kt`: the same five names |
| HarmonyOS | `CYLBadgeEvents.ts`: the same five names |
| Flutter, React Native, Mini Program | no `cyl.badge.*` literal in the files with "badge" in their name. Other files were not searched, so this shows no conflict, not full equality |

Authorization for these reads: the owner's prompt "raise the score following the repair steps", which includes steps 2 and 5. Read: the compare result, PR #824 metadata, file listings at the target, the badge event strings, and the pod sources that `pod install` downloads.

### 8.3 Other steps

| Step | Result |
|:--|:--|
| 6, React Native lockfile | `yarn install --frozen-lockfile --ignore-scripts` (Yarn 1.22.19), in a copy: succeeded, lockfile unchanged. The app was not built |
| 7, notes headers | five note files now say which findings PR #35 fixed, from its task log |
| 8, one score table | [Current platform scores](Cross-Platform-API.md#current-platform-scores-2026-11-30); stale task-log statuses already carry dated updates, and the handoff merge order has one |
| 9, secret scan | `gitleaks` over `origin/master..HEAD`, 47 commits at `bbe06af`: no leaks found. The commit with this section holds docs and one comment; it was not part of that scan |
| 10, hook and real device | not done: owner decisions |

### 8.4 Score

| Item | Max | Before | Now | Left open |
|:--|--:|--:|--:|:--|
| CI on the final head | 30 | 0 | 0 (30 when 9 / 9 pass) | CI |
| Dependency and cylbadge pins | 20 | 8 | 11 | root Example repin (+9): A' or B |
| Docs and task log | 15 | 9 | 15 | — |
| Public repository hygiene | 10 | 9 | 10 | — |
| Version and release | 10 | 5 | 5 | tag and publish after the merge (+5) |
| Unverified changes carried in | 10 | 4 | 8 | real-device evidence and the shipped hook (+2) |
| History and merge method | 5 | 5 | 5 | — |
| **Total** | **100** | **40** | **54** | **84 with CI** |

### 8.5 What the owner has to decide

1. cylbadge: approve A' (ClassifyMenu `317247e1` or another commit) or sign exemption B. +9, and closes G2: 93.
2. Keep or remove the shipped hook, and accept the missing real-device evidence or test a device. +2: 95.
3. After the merge, approve the 1.4.0 tag and publication. +5: 100.

## 9. Owner decisions and the repin (2026-11-30)

**Estimate: 65 / 100, and 95 / 100 only when `gh pr checks 36` shows all 9 checks passing on the head that carries this section.** With that, every gate passes and the score is above the threshold of 90. Without it the branch is not ready. The real result is a comment on PR #36.

### 9.1 Decisions, given by the owner

| Topic | Decision |
|:--|:--|
| cylbadge (G2) | A: pin the four CYLTabBarController pods at `e7bb672e` and move CollectionViewClassifyMenu to `317247e1` (called A' in section 8) |
| File-scope hook (M10) | keep it and document it: [File-Scope-Hook.md](File-Scope-Hook.md) |
| Real device (M7) | accept the merge on emulator and simulator evidence only; no real device on any platform |
| Release (M9) | tag 1.4.0 and publish after the merge |

The merge itself (step 13) is not among these decisions.

### 9.2 The repin

- Root `Podfile`: `CYLTabBarController`, `CYLAnimatedItem`, `CYLBadge`, `CYLUtils` at `e7bb672ede94742794ad52b208f812d6befbbb7f`; `CollectionViewClassifyMenu` at `317247e17162a9130b54d68c02c0bb1b2d688cc7`. `Podfile.lock` has no `dea0951e` or `59ce43cc` left.
- **`use_frameworks!` was needed.** With both new pins and static libraries, the build failed: `Cyclic dependency in module 'CYLBadge': CYLBadge -> CYLAnimatedItem -> CYLBadge`. With frameworks it succeeded (generic iOS Simulator, Debug, fresh DerivedData, no signing).
- Smoke launch: the app was installed and launched on a temporary iPhone 18 Pro simulator, and its process was still running after the screenshots. **Only the home screen was looked at**; no tag was tapped and no other screen or event was checked. The simulator was then shut down and deleted.

![Example home screen with the new pins](https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/merge-readiness-example-home-ios27.2.png)

*iOS 27.2, iPhone 18 Pro simulator, Debug build with the iOS 27.2 simulator SDK; library sources of `d5d422c` plus the new `Podfile` pins; 2026-11-30, simulator clock 13:19.*

- Remaining risk: both pins are unmerged commits (CYLTabBarController PR #824; CollectionViewClassifyMenu branch `feat/harmony`). If such a branch is rewritten and deleted, the pin can stop resolving. Move to the merged commits afterwards. `317247e1` has no test run reported by its session.

### 9.3 Score

| Item | Max | Section 8 | Now | Left open |
|:--|--:|--:|--:|:--|
| CI on the final head | 30 | 0 | 0 (30 when 9 / 9 pass) | CI |
| Dependency and cylbadge pins | 20 | 11 | 20 | move to merged commits later |
| Docs and task log | 15 | 15 | 15 | — |
| Public repository hygiene | 10 | 10 | 10 | — |
| Version and release | 10 | 5 | 5 | tag and publish after the merge (+5) |
| Unverified changes carried in | 10 | 8 | 10 | accepted by the owner: no real device |
| History and merge method | 5 | 5 | 5 | — |
| **Total** | **100** | **54** | **65** | **95 with CI; 100 after the 1.4.0 release** |

### 9.4 Not covered by this score

A later commit from another session (example app icons and a `resources` rule) may join this PR. This score does not cover it. By that session's report before pushing, the React Native app, the HarmonyOS example and the two iOS icon sets were not built. While they stay unbuilt, "Unverified changes carried in" is 8 instead of 10: **63 / 100, or 93 / 100 with CI**. CI builds none of the example apps except the iOS Example.

## 10. Merge preparation (2026-11-30)

**Estimate: 65 / 100 now; 95 / 100 only when `gh pr checks 36` shows all 9 checks passing on the head being merged.** The last 5 points need the merge, the 1.4.0 tag and publication. The per-job result is recorded as a comment on PR #36.

### 10.1 The commits described in section 9.4 have joined (`c261731`, `c5ff55f`)

They give the Android, Flutter, React Native and HarmonyOS examples the iOS example's app icon. What was checked, on copies of the tree:

| Change | Check | Result |
|:--|:--|:--|
| Flutter iOS icon set | `actool` compile of the asset catalog (not an app build) | no warning |
| React Native iOS icon set | `actool`, iPhone and iPad (the app's device family is `1,2`) | **defect:** the iPad 76x76@2x and 83.5x83.5@2x icons were missing. Fixed by adding the same two images from the Flutter set and their `Contents.json` entries; then no warning |
| React Native Android icons | `yarn install --frozen-lockfile --ignore-scripts`, then `./gradlew :app:processDebugResources` (JDK 21; resources, not a full app build) | BUILD SUCCESSFUL |
| HarmonyOS icons | DevEco toolchain, `hvigorw assembleHap` | BUILD SUCCESSFUL, unsigned HAP; not run |
| Android library example and Flutter APK | built by the other session (its report) | not repeated here |

With these checks, "Unverified changes carried in" stays at 10, and the 63 / 93 case of section 9.4 no longer applies to these commits. None of these example apps was launched, and CI builds only the iOS one.

### 10.2 Other preparation

| Item | Result |
|:--|:--|
| CI on `c5ff55f` (before this commit) | 8 of 9 had passed when this was written, including `SPM + Example build` with the new pins and `use_frameworks!`; Carthage was still pending |
| `project.pbxproj` | the committed project still linked the static pod library. `pod install` with the committed `Podfile` changes it to link and embed frameworks; that change is now committed |
| Publication rights | `pod trunk info` lists ChenYilong as owner; the newest published version is 1.3.0 |
| Tag format | the podspec uses `:tag => s.version.to_s`; existing tags have no `v`, so the tag is `1.4.0` |
| `pod spec lint` | cannot pass before the tag `1.4.0` exists |

### 10.3 After CI passes (not run; merging and publishing need the owner's go-ahead)

```bash
gh pr checks 36                                   # 9 of 9 on the head being merged
gh pr merge 36 --merge                            # merge commit, no squash; keep the branches
git fetch origin && git switch master && git merge --ff-only origin/master
git merge-base --is-ancestor eab21d1 HEAD         # the consumer pin stays reachable
# wait for CI on master to pass
git tag 1.4.0 && git push origin 1.4.0
pod spec lint CYLDeallocBlockExecutor.podspec
pod trunk push CYLDeallocBlockExecutor.podspec    # hard to undo
gh release create 1.4.0 --title 1.4.0 --generate-notes
```

Then tell the consumers to re-pin.

### 10.4 Coming next

The other session reported that it will add one more change to this PR: unified launch screens, including the root iOS Example. It is **not** in this score. Until it is checked, treat the score as not covering it.

## 11. Unified launch screens (2026-11-30)

**Score unchanged: 65 / 100, and 95 / 100 only when all 9 checks pass on the head being merged.** This section covers the change that section 10.4 announced. The other session's own commit was not pushed; the change was made and checked here.

### 11.1 Owner decisions

The picture is the 2016 one (called A), filling the screen, **aligned to the right edge**. Centred, it lost the whole `@` on a tall iPhone screen.

Source, in this repository's own history: `Example/Assets.xcassets/LaunchImage.launchimage/iPhone6-portrait@2x.png` (blob `37424d63`) and `iPhone6-Plus-portrait@3x.png` (blob `20713d45`), added in `c6e0a77` and removed in `1b9afcc` (2019-05-30). Copied byte for byte. The other session reported that the same files are in CYLTabBarController; that was not checked.

### 11.2 Changes and checks

| Platform | Change | Check |
|:--|:--|:--|
| iOS Example | `LaunchPicture.imageset`; the storyboard shows it, aspect ratio 750:1334, never smaller than the screen, right-aligned, centred vertically | `ibtool` and `actool` without messages for the picture; app build; rendering below |
| Flutter iOS example | same picture and layout | `ibtool` and `actool` only. Not built: Flutter is not installed on this Mac |
| React Native iOS example | same picture and layout; the two template text labels are removed | `ibtool` and `actool` only. Not built |
| Android examples (library, Flutter, React Native) | none | see 11.3 |
| HarmonyOS | none | see 11.3 |
| Mini Program | not applicable: no launch screen in the code package | — |

The old `LaunchImage` sets are left in place.

![Launch storyboard rendered on iPhone 18 Pro](https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/launch-screen-A-right-aligned-iphone18pro-ios27.2.png)

*iOS 27.2, iPhone 18 Pro simulator, 2026-11-30, simulator clock 15:18; iOS Example storyboard from the commit that adds this section (parent `8e60646`), compiled with `ibtool` of the same Xcode. **This is not the system launch screen:** a temporary harness app loaded the compiled storyboard and asset catalog and showed them as its window. It was also rendered the same way on an iPad mini simulator and filled the screen.*

**The system launch screen was not seen.** In a recording of the real app launch on a headless simulator the launch phase was black, and so was a recording of an earlier build with the old white storyboard. The cause was not found. Look at it on a device or in Simulator.app.

### 11.3 Android and HarmonyOS still show the app icon

- Android 12 (API 31) and higher: by the [splash screen guide](https://developer.android.com/develop/ui/views/launch/splash-screen) (read 2026-11-30 through a summarising fetch), the system splash shows an icon on a single background colour; `windowBackground` is used only when it is a colour. A full-screen picture would need an in-app splash screen, which is new code and was not added.
- HarmonyOS: the module has a start-window icon and background colour. The installed SDK's module schema also lists a `startWindow` profile; its fields and minimum API version were not checked, and the project supports API 12.

## 12. After the merge (2026-11-30)

**Score: 95 / 100. PR #36 is merged.** The 5 points left belong to the release, which is on hold.

### 12.1 Acceptance criteria of section 5, checked again

| # | Criterion | Evidence | Result |
|--:|:--|:--|:--|
| 1 | 9 of 9 checks pass on the merged commit | `gh pr checks 36` shows 9 passes; run `46340771317` succeeded on `0796a54`, the head that was merged | Met |
| 2 | The CI Example step passes with the final pins | `SPM + Example build` is one of the 9 passes | Met |
| 3 | `Podfile` and `Podfile.lock` agree, G2 closed | both name `e7bb672e` and `317247e1`; no `dea0951e` or `59ce43cc` in either. G2 as recorded in section 9. The pin comments were not reread | Met for the two files |
| 4 | `eab21d1` is an ancestor of the merged head | `git merge-base --is-ancestor eab21d1 origin/master` | Met |
| 5 | Merge commit; source branches kept | `6cee091` has parents `7466fd8` and `0796a54`. The branches of #28, #29, #31, #34, #35, #36 and #37 are still on the remote | Met |
| 6 | CI on `master` passes after the merge | run `46345780413` succeeded on `6cee091` | Met |

A search of `master` found no conflict markers.

### 12.2 The last 5 points: release on hold

Section 9.1 records the decision to tag and publish 1.4.0. A later record changes it: a comment on [PR #38](https://github.com/ChenYilong/CYLDeallocBlockExecutor/pull/38), written by another session, logs the owner's choice of option B, to release as **2.0.0** because of the remaining Objective-C differences. This session did not receive that choice from the owner.

| Blocker | Source | Needed |
|:--|:--|:--|
| The Objective-C API of 1.3.0 was missing on `6cee091` | PR #38 reports that a 1.3.0 client file failed with 6 errors (not rerun here) | Done for the methods and the constant: PR #38 merged as `d6f4fa9`. By its task log, two type names and the old header files are still missing |
| `CYLUtils` at `e7bb672e` requires `CYLDeallocBlockExecutor ~> 1.4`, so a 2.0.0 podspec makes `pod install` of the Example fail | the same PR #38 comment, from its local trial; not rechecked | A CYLTabBarController commit that allows 2.x, then move the Example pins |
| `master` still says 1.4.0 | podspec `s.version`; the README says "1.4.0, unreleased" | A separate version change |
| The release version needs a clear answer | sections 9.1 and the PR #38 comment disagree | The owner confirms 2.0.0 |
| Open request: remove `CYLAnimationEvent` and `CYLBadgeEvent` before releasing (items L1 to L6 of the CYLTabBarController badge document, relayed by another session) | not approved by the owner in this session; the names are still in 16 non-doc files on `master` | The owner decides: before the release, later, or never |

No tag, GitHub release or CocoaPods push was made. The newest tag is 1.3.0.

**Update 2026-12-01, on three rows of the table above:**

- **Version:** the owner confirmed 2.0.0. No version string has been changed yet.
- **Component event constants:** the owner asked for L1 to L5 before the release. They are in [PR #42](https://github.com/ChenYilong/CYLDeallocBlockExecutor/pull/42), open, with 9 of 9 checks passing on `eb11123`, including the Example build.
- **`CYLUtils`:** at `b1836328` (head of CYLTabBarController `feat/harmony-animated-item-engines` when read, with the owner's authorization) it requires `>= 1.4, < 3.0`, which allows 2.0.0. The Example pins have not moved there; that needs `pod install` on a Mac, and the build has to be checked again.

The score stays 95 / 100.

### 12.3 Still open, outside the 5 points

- The two Example pins point at commits that were unmerged when section 9 was written; move to merged commits (section 9.2). Their current state was not rechecked.
- `master` is still not protected.
- Gap M11 (Mini Program round 19 row 8): the fix belongs in CYLTabBarController; its current state was not checked. **Checked 2026-12-06** in the 1.100.5 sources: the three events are forwarded and the vendored copy has the `onResize` fix; the DevTools row was not run.
- [PR #39](https://github.com/ChenYilong/CYLDeallocBlockExecutor/pull/39) (Example UI) is open. This score does not cover it or the code of PR #38.
- A trial merge before #38 was merged showed that this section's change, #38 and #39 conflicted with each other only in [Lifecycle-Callbacks.md](Lifecycle-Callbacks.md), where each adds task-log entries. #39 needs the same resolution: keep all entries.
