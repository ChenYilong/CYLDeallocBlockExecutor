# Merge readiness: PR #36 into `master`

Assessed 2026-11-30. Branch `docs/learn-codebase-notes`, code and docs as of `d59833d`; `master` is `7466fd8`. The review was done with the advisor model. Scores are estimates, not measurements.

## 1. Verdict

**Not ready to merge. Estimated score: 40 / 100.** 30 of the missing points are CI, which has not finished on the consolidated branch. With CI green and nothing else changed, the score would be about 70, still under the threshold of 90.

Two gates are open: CI (G1) and the cylbadge decision (G2).

Nothing enforces these gates: GitHub reports `master` as **not protected**, so the merge button works today.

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
