# Merge readiness: PR #39 into `master`

Assessed 2026-11-30 with the advisor model. Branch `feat/example-liquid-glass`: the code of `b6e5243`, with `master` (`d6f4fa9`, which holds PR #38) merged in as `8efb65f`. Scores are estimates, not measurements. The standard is the one of [Merge-Readiness-PR36.md](Merge-Readiness-PR36.md).

Update 2026-12-01: `2ee7004` makes the dark gradient diagonal, and a later commit changes one line of `.claude/settings.json` (the file-scope hook entry no longer matches `Bash`, at the owner's request; the same line as in PR #41).

Update 2026-12-01, latest: O2 is fixed (the Log tab has the gradient) and flat style is checked after the direction change. **The score is 70 / 100 before the CI results for the head and 100 / 100 with them** (section 5). Where this differs from the figures below, this line is current.

Update 2026-12-01, local CI: **100 / 100 on `f0b7810`.** `f0b7810` is this branch with `master` (`7377a26`, which holds PR #41) merged in. A later commit that changes only Markdown documents and no job input needs no new run (`ci-cd` rule). This replaces the earlier scores and open items below.

- **G1:** the 10 jobs of `ci.yml` passed locally on `f0b7810` in a fresh clone on 2026-12-01: shellcheck; Node suites (58, 49 and 67 passed); the Swift package with warnings as errors; Carthage; the Example app after `pod install`; `pod lib lint`; lifecycle tests 99 / 99 in Debug and in Release on a simulator of this task, deleted afterwards; Flutter analyze and 45 tests; Android core 48 and binding 14 tests, none failed.
- **Where the local run differs from GitHub:** macOS 27.3 and Xcode 27.2 (27B52) with an iOS 27.2 simulator instead of `macos-26`; CocoaPods 1.17.0, Carthage 0.40.0, Node 22; Android on JDK 17, while the workflow uses 21. The first Android run failed before any test because this machine's default Java is 11. No job needed another session.
- **G5:** `MERGEABLE` at `f0b7810`. Read it again for the commit that is merged.
- **`.claude`:** identical to `master`. The one-line settings difference noted above and the advice in section 7 about PR #41 are resolved; `AGENTS.md` and the task log keep both sides.

Update 2026-12-01, after PRs #42 and #43 were merged: **100 / 100 on `2943de0`.** `master` (`eaac4a3`) is merged in. The only conflict was in `AGENTS.md`; both additions under the `example` tag are kept. The 10 jobs of `ci.yml`, including the new "No dependencies on any port" step, passed locally on `2943de0` in a fresh clone: Node 58, 49 and 67 passed; lifecycle tests 98 / 98 in Debug and in Release; Android core 47 and binding 14, none failed (JDK 17); Flutter 45; the Swift package, Carthage, the Example app and `pod lib lint` passed. The lifecycle and Android core counts are one lower than on `f0b7810`; PR #42 changed those tests. Same machine and tool versions as in the update below. `MERGEABLE` at `2943de0`. The Example was built, not launched again, with the library of PR #42. On `c8940f4`, GitHub's Carthage job had failed without running a step ("not acquired by Runner of type hosted"); it was not a code result.

## 1. Verdict

**Estimated score: 69 / 100 until CI passes on the head, 99 / 100 once it does** (first assessed at 68 and 98; section 5 has the later decisions). The threshold is 90 with every gate passed. The last point needs the owner (O2 in section 5). Merging is not part of this assessment and has not been authorized.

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

G5 update 2026-12-01: `2ee7004` was `MERGEABLE`. Read it again for the commit that is merged.

## 4. Score

| Item | Max | Now | With CI | Left open |
|:--|--:|--:|--:|:--|
| CI on the final head | 30 | 0 | 30 | 9 / 9 on the head |
| Dependency and cylbadge pins | 20 | 20 | 20 | move to merged commits later |
| Docs and task log | 15 | 15 | 15 | — |
| Public repository hygiene | 10 | 10 | 10 | — |
| Version and release | 10 | 10 | 10 | — (no library change, no release) |
| Unverified changes carried in | 10 | 10 | 10 | — |
| History and merge method | 5 | 5 | 5 | merge commit, branch kept; checked at merge time |
| **Total** | **100** | **70** | **100** | |

### Repaired during this assessment

| Gap | Fix |
|:--|:--|
| A `Podfile` comment gave a wrong cause for a failed `pod install` (the cause was a stale local `Pods` folder). A second `pod` line was never tried in a fresh clone; one line is the convention here, not a known requirement | Sentence removed (`fe81813`); `pod install` changed only the Podfile checksum |
| Conflict with `master` after PR #38 merged | `master` merged in (`8efb65f`) |
| No run below iOS 26 and none on iPad | Section 6 |
| The `AGENTS.md` pointer named two of the three `instructions.md` sections | Third section named |
| A task-log status still said long press and More / Less were not rechecked | Dated update appended |
| A second version of the file-scope rule change was on this branch, beside PR #41 | Reverted (`8efb65f` has no policy file change against `master`) |

## 5. Decisions

The owner asked that the advisor decide, on the owner's behalf, questions that an earlier instruction or decision already answers (the `ask-owner` rule proposed in PR #41).

| ID | Question | Result |
|:--|:--|:--|
| O1 | Accept simulator-only evidence? | **Accepted, decided by the advisor.** Basis: for PR #36 the owner accepted emulator and simulator evidence only, with no real device on any platform ([section 9.1](Merge-Readiness-PR36.md#91-decisions-given-by-the-owner)). The Reduce Motion check made on `0299b59` still applies: no motion or animation line of the Example changed from there to `b6e5243`, nor by the direction change below. Still not run: iOS 15, 16 and 18, landscape, and any real device |
| — | Dark gradient direction | **Diagonal, like light; decided by the advisor.** Basis: the request in the task log that names the reference image as the wanted result; the dark half of that image runs diagonally. Colors unchanged |
| O2 | The Log tab has no gradient, although the rule covers the screens of the tab bar | **Open, for the owner.** The Log screen's background is the visible result of the "Random background" demo (`Example/ViewController.swift`, set on load, on a tap and again when the appearance changes); Home's gradient hides that demo on Home. A gradient on Log would leave the demo with no visible result. No earlier decision covers this |

Diagonal check: iPhone 18 Pro simulator, iOS 27.2, glass, dark, built from the Example sources of the commit that adds this picture (the library in that build predates PR #38), 2026-11-30 23:52. On one row above the content the left edge reads `#000640` and the right edge `#002F54`; waves moved. A tap on the switch timed out in the test tool, so flat was **not** checked after this change; both styles use the same backdrop.

![iPhone 18 Pro, iOS 27.2 simulator, glass, dark, diagonal gradient, 2026-11-30 23:52](https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/example-dark-diagonal-glass-iphone18pro-ios27.2.png)

### O2 fixed (2026-12-01)

The owner's instruction "continue fix TODO (missing points) for merge this pr to master" is the basis. The advisor was rate limited and did not review this change. The conflict is removed, not decided: the Log screen has the same moving gradient behind clear cells, and the "Random background" demo now colors only the capsule behind the Log title. The teal bar behind it is the Example's navigation bar color from `AppDelegate`, unchanged.

Checked: iPhone 18 Pro simulator, iOS 27.2, a build of this change with the library of `master` (after PR #38), 2026-12-01 00:52 to 01:19. The capsule showed a different random color in each run; the rows are readable in light and dark. Flat style: Home in dark mode (diagonal) and the Log screen in light mode after tapping the theme tag. Waves on the Log screen were seen in the pictures; motion there was not measured. The test tool cannot read the Log screen's 600,000 rows, so taps were made only on Home.

| Log, glass, light (00:52) | Log, glass, dark (01:01) | Home, flat, dark (01:16) | Log, flat, light (01:19) |
|:-:|:-:|:-:|:-:|
| ![iPhone 18 Pro, iOS 27.2 simulator, Log, glass, light, 2026-12-01 00:52, b905d89](https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/example-logtab-glass-light-iphone18pro-ios27.2.png) | ![iPhone 18 Pro, iOS 27.2 simulator, Log, glass, dark, 2026-12-01 01:01, b905d89](https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/example-logtab-glass-dark-iphone18pro-ios27.2.png) | ![iPhone 18 Pro, iOS 27.2 simulator, Home, flat, dark, 2026-12-01 01:16, b905d89](https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/example-logtab-home-flat-dark-iphone18pro-ios27.2.png) | ![iPhone 18 Pro, iOS 27.2 simulator, Log, flat, light, 2026-12-01 01:19, b905d89](https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/example-logtab-flat-light-iphone18pro-ios27.2.png) |

Pictures built from the Example sources of the commit that adds them.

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

Update 2026-12-01: the two runs in the table above were made before the dark gradient became diagonal in `2ee7004`, so their dark pictures show the earlier top-to-bottom direction.

## 7. Known risks and merge order

- `e7bb672e` is on CYLTabBarController PR #824, which was open when [Merge-Readiness-PR36.md](Merge-Readiness-PR36.md) was written. Another session reports that it is an ancestor of that branch's head `082a5bc2`; not checked here.
- Trial merges on 2026-11-30: PR #40 conflicts with this branch in `docs/Lifecycle-Callbacks.md`; PR #41 in that file and `AGENTS.md`. Whichever merges later keeps every task-log block and both `AGENTS.md` changes.
- CI builds the Example and does not launch it.

Update 2026-12-01: PR #40 was merged into `master` (`920ee29`) and `master` is merged into this branch again; the only conflict was the task log, and every line of both sides is kept. A trial merge with PR #41 now also conflicts in `.claude/settings.json`, because #41 adds entries around the changed line. There, take #41's file: it holds the same matcher line.

## 8. Steps to merge

1. Wait for CI on the head: 9 of 9 (G1).
2. (O2 is fixed.)
3. Read G3 to G5 again, then, only with the owner's permission: `gh pr merge 39 --merge`.
4. Watch CI on `master`. No tag and no release.
