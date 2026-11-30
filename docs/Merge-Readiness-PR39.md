# Merge readiness: PR #39 into `master`

Assessed 2026-11-30 with the advisor model. Branch `feat/example-liquid-glass`: the code of `b6e5243`, with `master` (`d6f4fa9`, which holds PR #38) merged in as `8efb65f`. Scores are estimates, not measurements. The standard is the one of [Merge-Readiness-PR36.md](Merge-Readiness-PR36.md).

## 1. Verdict

**Estimated score: 68 / 100 until CI passes on the head, 98 / 100 once it does.** The threshold is 90 with every gate passed. The last 2 points need the owner (section 5). Merging is not part of this assessment and has not been authorized.

## 2. What the PR changes

- The iOS Example: Liquid Glass first with a flat switch; the tag list folds after three rows with the default tail control; a two-color gradient with moving waves behind Home, pale in light mode and dark in dark mode.
- The Example's pods: the `CYLFlatDesignTabBar` subspec, which brings in `lottie-ios` 4.6.1. The pinned commits are unchanged.
- The `example` rule in `AGENTS.md`, `instructions.md` and `cyl-example-demo`, the task log and screenshots.
- The published library: no change by this PR.

## 3. Gates

| Gate | Requirement | Result |
|:--|:--|:--|
| G1 | All CI checks pass on the exact commit being merged | **Check on the head:** `gh pr checks 39`. `b6e5243` passed 9 / 9; every later push needs its own run |
| G2 | cylbadge: pins unchanged, or a signed decision | Pass: the four CYLTabBarController pods stay at `e7bb672e` |
| G3 | No credentials or private data in what reaches `master` | Pass within limits: `gitleaks` over `origin/master..HEAD` found no leaks and a pattern search of added lines found no local paths. Screenshots were checked by eye, not by the scanner |
| G4 | Pinned commit `eab21d1` stays reachable | Pass (`git merge-base --is-ancestor`) |
| G5 | No conflict markers; mergeable | Pass at `8efb65f` (`MERGEABLE`) after merging `master`. The only conflict was the task log; every line of both sides is kept. Read again before merging |

## 4. Score

| Item | Max | Now | With CI | Left open |
|:--|--:|--:|--:|:--|
| CI on the final head | 30 | 0 | 30 | 9 / 9 on the head |
| Dependency and cylbadge pins | 20 | 20 | 20 | move to merged commits later |
| Docs and task log | 15 | 15 | 15 | — |
| Public repository hygiene | 10 | 10 | 10 | — |
| Version and release | 10 | 10 | 10 | — (no library change, no release) |
| Unverified changes carried in | 10 | 8 | 8 | owner decisions O1 and O2 (+2) |
| History and merge method | 5 | 5 | 5 | merge commit, branch kept; checked at merge time |
| **Total** | **100** | **68** | **98** | |

### Repaired during this assessment

| Gap | Fix |
|:--|:--|
| A `Podfile` comment gave a wrong cause for a failed `pod install` (the cause was a stale local `Pods` folder). A second `pod` line was never tried in a fresh clone; one line is the convention here, not a known requirement | Sentence removed (`fe81813`); `pod install` changed only the Podfile checksum |
| Conflict with `master` after PR #38 merged | `master` merged in (`8efb65f`) |
| No run below iOS 26 and none on iPad | Section 6 |
| The `AGENTS.md` pointer named two of the three `instructions.md` sections | Third section named |
| A task-log status still said long press and More / Less were not rechecked | Dated update appended |
| A second version of the file-scope rule change was on this branch, beside PR #41 | Reverted (`8efb65f` has no policy file change against `master`) |

## 5. Owner decisions

| ID | Question | Effect |
|:--|:--|:--|
| O1 | Accept simulator-only evidence: no real device; not run on iOS 15, 16 or 18; landscape not checked; Reduce Motion last checked on `0299b59`, before the final light colors | part of the +2 |
| O2 | The Log tab has no gradient, although the first request covers the screens of the tab bar. It keeps its random-background demo. Keep it, or add the gradient | part of the +2 |
| — | Dark mode runs top to bottom; the reference picture's dark half runs diagonally. A look choice, not scored | none |

## 6. Runs on other systems

Build: Xcode 27.2, iOS Simulator, the Example sources of `b6e5243` (unchanged since), built before PR #38 was merged in. PR #38 says its Swift calls are unchanged; CI builds the merged head. Simulators of this task only, deleted afterwards. Original pixels.

| Device and system | Checked | Result |
|:--|:--|:--|
| iPhone 15, iOS 17.5, 22:39 to 22:41 | launch, waves, light and dark, flat switch and back, tail fold, a tag tap | waves moved (30.6% of the wave area changed, 0% of the content); the fold expanded; the tap opened the Log screen; the app stayed alive. Below iOS 26 the "glass" style is the libraries' fallback: translucent capsules and an ordinary bottom bar |
| iPad Pro 11-inch (3rd generation), iOS 27.2, 23:04 to 23:05, portrait | launch, waves, light and dark, flat switch | waves moved (21.8% of the wave area, 0% of the content); all tags fit within three rows, so no fold control; the app stayed alive |

| iPhone 15, iOS 17.5, glass, light | iPhone 15, iOS 17.5, flat, light | iPhone 15, iOS 17.5, glass, dark |
|:-:|:-:|:-:|
| ![iPhone 15, iOS 17.5 simulator, glass, light, b6e5243, 2026-11-30 22:39](https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/example-merge-check-glass-light-iphone15-ios17.5.png) | ![iPhone 15, iOS 17.5 simulator, flat, light, b6e5243, 2026-11-30 22:41](https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/example-merge-check-flat-light-iphone15-ios17.5.png) | ![iPhone 15, iOS 17.5 simulator, glass, dark, b6e5243, 2026-11-30 22:40](https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/example-merge-check-glass-dark-iphone15-ios17.5.png) |

| iPad Pro 11-inch, iOS 27.2, glass, light | iPad Pro 11-inch, iOS 27.2, glass, dark |
|:-:|:-:|
| ![iPad Pro 11-inch, iOS 27.2 simulator, glass, light, b6e5243, 2026-11-30 23:04](https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/example-merge-check-glass-light-ipad-pro11-ios27.2.png) | ![iPad Pro 11-inch, iOS 27.2 simulator, glass, dark, b6e5243, 2026-11-30 23:04](https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/example-merge-check-glass-dark-ipad-pro11-ios27.2.png) |

Earlier iPhone 18 Pro, iOS 27.2 evidence is in the task log.

## 7. Known risks and merge order

- `e7bb672e` is on CYLTabBarController PR #824, which was open when [Merge-Readiness-PR36.md](Merge-Readiness-PR36.md) was written. Another session reports that it is an ancestor of that branch's head `082a5bc2`; not checked here.
- Trial merges on 2026-11-30: PR #40 conflicts with this branch in `docs/Lifecycle-Callbacks.md`; PR #41 in that file and `AGENTS.md`. Whichever merges later keeps every task-log block and both `AGENTS.md` changes.
- CI builds the Example and does not launch it.

## 8. Steps to merge

1. Wait for CI on the head: 9 of 9 (G1).
2. Owner answers O1 and O2.
3. Read G3 to G5 again, then, only with the owner's permission: `gh pr merge 39 --merge`.
4. Watch CI on `master`. No tag and no release.
