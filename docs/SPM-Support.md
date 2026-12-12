# Swift Package Manager support of the iOS core

This document is in English only. It assesses how well this repository works as a Swift Package Manager (SwiftPM) dependency, sets the
scoring rubric and the acceptance gates, and gives the plan. It was written on 2026-12-02 after reading CYLTabBarController's
[Swift package slimming](https://github.com/ChenYilong/CYLTabBarController/blob/feat/harmony-animated-item-engines/docs/Swift-Package-Slimming.md)
and [on-demand engines](https://github.com/ChenYilong/CYLTabBarController/blob/feat/harmony-animated-item-engines/docs/Swift-Package-On-Demand-Engines.md)
documents (branch `feat/harmony-animated-item-engines`). The score rules are the same ones: a row scores only when its command and its output
are in this document; measured results are kept apart from untested ones. 1 MB is 1,000,000 bytes unless a tool prints MiB.

**Who needs what.** CYLTabBarController (Core, `CYLUtilsKit`) depends on this library. For its SwiftPM support to work, this library must be a
package that others can resolve, build and download cheaply. The reviewer of this assessment is the advisor of the session; the plan is
written so that a Sonnet session can run the code steps.

## Verdict

**Score on 2026-12-02: 43 / 100.** The package itself works in Swift and in Objective-C. What holds the score down is **versioning** (no
release tag contains `Package.swift`; tags are the owner's) and the **download size** (about 40 MB cold, against a goal of 10 MB). One
fact decides the order of the work, and it was tested (see "Measured: a version cannot depend on a revision"): SwiftPM refuses a package
that is required by version (`from:`) when that package pins a dependency by revision. CYLTabBarController pins this library by
`revision:`, so **no project can depend on CYLTabBarController by version until this repository has a tag and CYLTabBarController uses it.**

## Scoring rubric (100 points, fixed on 2026-12-02)

| Row | Criterion | Pts | Now | Evidence or gap |
|:--|:--|--:|--:|:--|
| | **A. Builds and consumers** | **25** | **15** | |
| A1 | Package builds for the iOS Simulator, warnings as errors | 5 | 5 | CI job `SPM + Example build`, completed green on `c546b74` (run 46481889143) |
| A2 | A Swift package consumer by path builds | 4 | 4 | `Tests/check-spm-consumers.sh`, run locally on `99fbeda`: `** BUILD SUCCEEDED **` |
| A3 | An Objective-C package consumer (`@import`) builds | 4 | 4 | same script, same run |
| A4 | A remote-URL consumer: cold cache, the current SHA, tests on a simulator | 5 | 2 | resolve measured below; tests passed only for the pre-rewrite `c642323`, which no longer exists |
| A5 | An Objective-C **app** in a real Xcode project builds | 4 | 0 | not done |
| A6 | A Swift 6 language-mode consumer compiles | 3 | 0 | not tested |
| | **B. Versions and identity** | **25** | **2** | |
| B1 | A release tag that contains `Package.swift`, so `from:` resolves | 12 | 0 | no tag has it; the newest is 1.3.0. Owner |
| B2 | A CI check that `Package.swift` and the podspec agree (platform, sources, Swift version) | 5 | 0 | not done |
| B3 | All dependents use one URL and one current revision, fetchable by a plain clone | 6 | 0 | see "Dependents" below |
| B4 | A consumer whose manifest is tools-version 5.9 resolves | 2 | 2 | the consumers above are 5.9 |
| | **C. Download size** | **30** | **11** | rules below the table |
| C1 | This package's `repositories/` share, cold: at most 10 MB = 15, at most 50 MB = 7 | 15 | 15 | 39.6 MB for this repository; the source mirror [CYLDeallocBlockExecutor-Swift](https://github.com/ChenYilong/CYLDeallocBlockExecutor-Swift) (tag 1.4.0) is 120 KB, cold, measured 2026-12-03; dependents use the mirror URL |
| C2 | This package's `checkouts/` share: at most 5 MB = 5, at most 15 MB = 2 | 5 | 0 | 15.5 MB, measured below |
| C3 | No image under `docs/` in any head or tag, plus a CI guard | 5 | 3 | no image left (checked on the rewrite); the guard is missing |
| C4 | SwiftPM, CocoaPods and a plain clone side by side, with the conditions | 5 | 1 | the plain clone is measured; CocoaPods is not |
| | **D. CI and documents** | **20** | **15** | |
| D1 | The consumer step is green on GitHub | 4 | 2 | local only; the run of `fc8da8c` had not finished when this was written |
| D2 | A remote-URL consumer job in CI: push events, `revision: $GITHUB_SHA`, cold | 3 | 0 | not done |
| D3 | CocoaPods, Carthage and the Example are unaffected | 3 | 3 | the nine jobs of `ci.yml` were green on `c546b74` |
| D4 | SPM entries in the README and `docs/Usage-iOS.md`, honest about the missing tag | 3 | 3 | done in `99fbeda` |
| D5 | This document: measured kept apart from untested, wrong claims corrected | 4 | 4 | this file and its corrections section |
| D6 | A map of CYLTabBarController's rows to this repository | 3 | 3 | the next section |

**Measuring C1 and C2:** a consumer package that depends on this repository by URL, a new `-clonedSourcePackagesDirPath`, the package
cache switched off (`-disablePackageRepositoryCache`), no `Package.resolved`, then `du -sk` of this package's folders in `repositories/`
and `checkouts/`. A score of 95 or more is needed, together with all gates below.

## Acceptance gates (all must hold)

1. A cold remote-URL consumer resolves and builds, in Swift and in Objective-C, and its tests pass on an own simulator. Until the tag
   exists the consumer uses the final head SHA.
2. This package's `repositories/` share is 10 MB or less, measured cold (row C1).
3. `from: "1.4.0"` resolves.
4. GitHub CI is green on the final head, including the consumer steps.
5. Every dependent uses one URL and one current revision or tag.
6. A CI guard prevents any image under `docs/`.

## What CYLTabBarController's rubric needs from this repository

| Its row | What it asks | Here, 2026-12-02 |
|:--|:--|:--|
| 3b | The CYLDeallocBlockExecutor share is 10 MB or less | **39.6 MB** (it measured 78.0 MB before the rewrite). Not met |
| 4c | A remote URL consumer works cold | Works: resolve in 18 s on one network |
| 4d | An Objective-C app builds in Xcode | The Objective-C **package** consumer builds; a real app project is plan step 7 |
| 4e | One URL and one revision across the dependents; a 5.9-manifest consumer resolves | 5.9 resolves. The revision is not one yet (next section) |

**Dependents.** CYLTabBarController pins `4276a6da` (its `Package.swift` and `Podfile`); CYLSearchViewController pins `eab21d10`. The history
rewrite of this repository on 2026-12-02 changed both: `4276a6da` is now `1131f555`, `eab21d10` is now `d8d1470a`. The two pins were also
three commits apart before. Until a tag exists they must at least use the same revision. Moving a pin belongs to each dependent's session.

## Measured: a remote consumer, cold (2026-12-02)

Conditions: Xcode 27.2 (Swift 6.4.2), a tools-version 5.9 package that depends on this repository by URL and `revision:
fc8da8c399b64049a7e1b8ef2313bcc96c22c1ed`, a new `-clonedSourcePackagesDirPath`, `-disablePackageRepositoryCache`, no `Package.resolved`,
the network of this Mac. One run, so the time is not a benchmark.

```
xcodebuild -resolvePackageDependencies -clonedSourcePackagesDirPath <new folder> -disablePackageRepositoryCache
  -> exit 0 in 18 s: "Fetching from https://github.com/ChenYilong/CYLDeallocBlockExecutor.git", "Checking out fc8da8c… of package"
du -sk repositories/*   -> 39.6 MB   (git size-pack 39.42 MiB; 37 refs/heads, 41 refs/pull, 6 refs/tags)
du -sk checkouts/*      -> 15.5 MB
```

For comparison, from the same repository on the same day: a plain clone of heads and tags, 25 MB; `git archive master Package.swift
CYLDeallocBlockExecutor LICENSE`, **0.10 MB** (what SwiftPM needs to build the library). So the library is 0.10 MB of a 15.5 MB checkout.
SwiftPM clones with `git clone --mirror`, so the 41 `refs/pull` references count (see the slimming document of CYLTabBarController).

## Measured: a version cannot depend on a revision (2026-12-02)

Three local git repositories, Swift 6.4.2: `C` (tagged `1.0.0`); `B` (tagged `1.0.0`) depends on `C` by `revision:`; `A` depends on `B` with
`from: "1.0.0"`. `swift package resolve` in `A`:

```
error: Dependencies could not be resolved because root depends on 'b' 1.0.0..<2.0.0.
'b' >= 1.0.0 cannot be used because no versions of 'b' match the requirement 1.0.1..<2.0.0 and package 'b' is required using a
stable-version but 'b' depends on an unstable-version package 'c'.
```

So as long as CYLTabBarController (or its source mirror) requires this library by `revision:`, a project that requires CYLTabBarController by
version cannot resolve. A project that requires it by `branch:` can. This is why row B1 carries the most points.

## Measured earlier today (kept for the record)

- Before the history rewrite a peer measured 78 MB for the mirror clone of this repository (76 MB pack, 84 references).
- A Swift package consumer and an Objective-C package consumer (`@import CYLDeallocBlockExecutor`) built for the iOS Simulator by path, and a
  Swift consumer by URL and commit passed 2 tests on an iOS 27.2 simulator (before the rewrite; the commit has a new ID now).

## Not tested

- A real Objective-C **app** project with the package added in Xcode (row A5).
- A Swift 6 language-mode consumer and strict concurrency (row A6).
- The same configuration through CocoaPods (row C4).
- Whether `from:` resolves for this package alone: it needs a tag, which only the owner can create. Until then the README says to use
  `branch:` or `revision:`.

## Plan

**Code steps for a Sonnet session**, static code first, then one test batch, then one push (CI is the scarce resource):

| Step | Rows | What to do | Done when |
|:--|:--|:--|:--|
| 1 | A4, D2 | A CI job `spm-remote-consumer`, **push events only**: a consumer package by `url:` and `revision: $GITHUB_SHA`, cold cache paths, builds for the iOS Simulator and runs a test | The job is green on a pushed head and fails on a head that breaks the package |
| 2 | A6 | A consumer fixture compiled with `-swift-version 6`. If the public API gives errors, **stop and report them**: changing a published API is the owner's call | Builds, or the error list is in this document |
| 3 | B2 | `Tests/check-spm-podspec-parity.sh`: platform, Swift version and source folder of `Package.swift` equal the podspec's; a CI step; shellcheck clean | Fails when one side changes |
| 4 | C3 | `Tests/check-no-docs-images.sh`: fails on any image under `docs/` in the checkout; a CI step | Fails on a test image |
| 5 | A5 | An Objective-C app fixture (`.xcodeproj`) with a local package reference, built in CI. Lowest priority | `xcodebuild` builds it |

**Owner items** (stated, not asked):

- **B1, the largest row: the release tag.** A tag that contains `Package.swift` (1.4.0 is planned and unreleased) is needed before any
  version requirement resolves, and CYLTabBarController must then require this library by version. Tags and releases are the owner's.
- **C1, the share of 10 MB or less: a source-mirror repository.** It holds only `Package.swift`, `CYLDeallocBlockExecutor/` and `LICENSE`
  (0.10 MB, against 39.6 MB) and is synced by a script, as `CYLTabBarController-Swift` is for CYLTabBarController (its
  `scripts/sync-spm-mirror.sh`). The 41 `refs/pull` references cannot be removed by a push, and GitHub does not remove data that is not
  sensitive, so a purge cannot be expected. A mirror has a cost: SwiftPM takes the package identity from the last part of the URL, so every
  dependent changes its URL together; the product stays `CYLDeallocBlockExecutor`. Creating or releasing that repository is the owner's.
  Until then a sync script and a README template can be prepared in this repository, but not used.
- The slimming document of CYLTabBarController says "no history rewrite of … CYLDeallocBlockExecutor". The owner ordered this repository's
  rewrite on 2026-12-02 and it was done, so that line is out of date.

## Corrections

- Earlier on 2026-12-02 the task log, the PR description and the notes sent to peers said that the old objects stay "until GitHub Support
  purges them". The slimming document of CYLTabBarController cites GitHub's page: Support does not remove data that is not sensitive. Do
  not expect a purge.
- The same notes put the mirror clone at about 80 MB after the rewrite. A cold SwiftPM resolve at `fc8da8c` measured 39.6 MB. The reason
  for the difference was not found (GitHub may have repacked); use the measured number and measure again before relying on either.

## Status of the plan (2026-12-02, later)

Sonnet steps 1 to 5 are implemented and were run locally on commit `0b88d5d`/`ae92c48`:

| Step | Result |
| :-- | :-- |
| 1. Cold remote consumer by URL and revision (`Tests/check-spm-remote-consumer.sh`, CI job `spm-remote-consumer`, runs on pull requests and pushes) | Passed locally at `fc8da8c` on an iOS 27.2 simulator: resolved cold in 65 s, `repositories/` 40 MB, `checkouts/` 15 MB, 2 consumer tests, 0 failures. The CI job runs on the head commit of a pull request, so it is not skipped. |
| 2. Swift 6 consumer (`Tests/SPMConsumers/Swift6`) | Builds, no change to the public API needed. |
| 3. `Tests/check-spm-podspec-parity.sh` | Passes; fails when the iOS target or source folder differ (checked). |
| 4. `Tests/check-no-docs-images.sh` | Passes; fails on any image or video under `docs/` (checked). |
| 5. Objective-C app project (`Tests/SPMConsumers/ObjCApp`) | Builds for the iOS Simulator. |

The score is not re-computed here: gate "GitHub CI green on the final head" and the owner items (1.4.0 tag, source mirror) are still open.

## Update after the release (2026-12-02, later)

The owner ordered the tag and the publication, so row B1 and gate 3 are met; the rows above are kept as written.

| Item | Result |
| :-- | :-- |
| B1, release tag with `Package.swift` | Done: annotated tag `1.4.0` (object `35cdc5b6`) on the master merge commit `7c636dde`; the release script and the Release workflow are in PR #46 |
| Gate 3, `from: "1.4.0"` resolves | Done: a cold package resolved "Checking out 1.4.0" and built for the iOS Simulator |
| CocoaPods | Done: trunk lists 1.4.0; GitHub Release `1.4.0` has the Carthage XCFramework |
| Still open | Gate 5 (every dependent on one tag: CYLTabBarController and CYLSearchViewController switch to `from: "1.4.0"`), the guard against images under `docs/` is in CI (done), the source mirror (owner item C1), the secret `COCOAPODS_TRUNK_TOKEN` for the Release workflow |

## Feature completeness after the CocoaPods to SwiftPM migration (2026-12-04)

Owner-ordered; the rubric and plan are the advisor's. Rows of the earlier rubric about CocoaPods or CI describe the state of 2026-12-02. The repository has one podspec, `CYLDeallocBlockExecutor.podspec`.

**Scoring rule:** a capability the owner removed (CocoaPods commands in CI, `pod` snippets in the README) or one lost to the read-only trunk is not deducted. Only what SwiftPM is meant to keep is scored.

### T1. `Package.swift` and the podspec (38 / 40)

| Item | `Package.swift` | Podspec | Points | Score |
| :-- | :-- | :-- | :-- | :-- |
| Sources (8 Swift files, no other file) | `path: CYLDeallocBlockExecutor` | `CYLDeallocBlockExecutor/**/*.swift` | 8 | 8 |
| Platform | iOS 15 | iOS 15.0 | 4 | 4 |
| Swift language mode | tools 5.9 (Swift 5) | 5.0 | 4 | 4 |
| Module name | `CYLDeallocBlockExecutor` | same | 4 | 4 |
| Dependencies | none | none | 4 | 4 |
| Resources | none | none | 4 | 4 |
| Version | git tag | `s.version`, tied to the tag by `check-tag` | 4 | 4 |
| Metadata (summary, license, author) | no such field; `LICENSE` is in the repository and the mirror | yes | 4 | 2 |
| Objective-C consumers (`Tests/check-spm-consumers.sh`: package and Xcode app) | builds | framework | 4 | 4 |

### T2. The Example's former pods (15 / 25)

| Former pod | Now | Points | Score |
| :-- | :-- | :-- | :-- |
| `CYLTabBarController/Core` | `CYLTabBarController-Swift` 1.100.2 | 4 | 4 |
| `CYLFlatDesignTabBar` subspec (Lottie) | in the mirror's `CYLTabBarController` target, trait `Lottie`; compiles, not run | 5 | 2 |
| `CYLAnimatedItem`, `CYLBadge`, `CYLUtils` | through the tab bar product | 3 | 3 |
| `CollectionViewClassifyMenu` | `CollectionViewClassifyMenu-Swift` 1.0.1 | 3 | 3 |
| This library by `:path` | committed link `.example-packages/` | 3 | 3 |
| Run time: glass, flat, glass; tag fold; long press | not run | 7 | 0 |

### T3. Tooling and consumers (21 / 35)

| Item | Evidence | Points | Score |
| :-- | :-- | :-- | :-- |
| Check before release | `release.sh spm`: manifest, Debug and Release, simulator and device | 8 | 8 |
| Podspec validity | the parity guard reads 3 fields | 4 | 1 |
| GitHub CI green on the head of pull request 55 | no result (Actions incident) | 8 | 0 |
| SwiftPM consumers by tag | `verify-spm 1.4.0`, both URLs | 5 | 5 |
| Carthage from a plain checkout | builds; 111 MB of the Example's packages were downloaded before the split (2026-12-04); after it none (see the check below) | 5 | 5 |
| CocoaPods users of 1.4.1 | `:git` with `:tag`, untested; library sources equal 1.4.0 | 5 | 4 |

**Total: 74 / 100.** About 98 is the most possible (SwiftPM has no metadata fields).

**Complete** means at least 95, and: GitHub CI green on the head; the Example run on a simulator with labeled screenshots; no live document tells anyone to run `pod` for the Example or CI.

### Plan

| Order | Step | Points |
| :-- | :-- | :-- |
| 1 | GitHub CI result on the head; trigger `ci.yml` by hand if no run appears after the incident | +8 |
| 2 | Run the Example on an own simulator: style switch, tag fold, long press, light and dark | +10 |
| 3 | Podspec text checks in the parity guard (name, source URL, license file, version) | +3 |
| 4 | Move the Example into its own Xcode project, so Carthage downloads nothing; verify before adopting | +2 |

**Rescore 2026-12-04:** step 3 done (the guard now also compares name, source URL, version and license file): podspec validity 4 / 4, **total 77 / 100.**

**Rescore 2026-12-04, plan step 2** (Example built from `fed6bc5`, own iOS 27.2 iPhone 18 Pro simulator): the style switch gives the flat tab bar and back, an expanded section and the long-press popover work, light and dark. Not checked: folding the section again. Flat subspec row 5 / 5, run-time row 6 / 7, **total 86 / 100.** Open: GitHub CI green on the head (8), Carthage downloads (2), metadata (2, not possible in SwiftPM), CocoaPods `:tag` consumer untested (1), the second fold tap (1).

![SwiftPM Example](https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/spm-example-iphone18pro-ios27.2-fed6bc5.png)

**Rescore 2026-12-04:** GitHub CI green on `3ee8634` (run 47251728054, every job): +8, **total 94 / 100.** Open: Carthage downloads (2), metadata (2, not possible in SwiftPM), CocoaPods `:tag` consumer untested (1), folding the section again (1).

**Check 2026-12-04, head `b59d6dd` of pull request 55:** every job of the GitHub run is green, including `Carthage`, `SwiftPM package (release check)`, both lifecycle tests and `SPM remote consumer`. Total stays **94 / 100**. The open rows need macOS: Carthage still downloads the Example's packages (the Example shares `CYLDeallocBlockExecutor.xcodeproj` with the framework; splitting it was not done because a hand-edited `.pbxproj` could not be built here), the CocoaPods `:tag` consumer, and folding a section again.

**Linux check 2026-12-04** (Swift 6.0.3 toolchain from download.swift.org, Ubuntu 24.04, x86_64; nothing is compiled, UIKit does not exist there):

| Check | Result |
| :-- | :-- |
| `swift package dump-package` and `describe` on `Package.swift` | Parses: tools 5.9, iOS 15, one library product and target, no dependencies |
| `Tests/check-spm-podspec-parity.sh`, `Tests/check-no-docs-images.sh` | Pass |
| `dump-package` of the three consumer fixtures (`Tests/SPMConsumers/{ObjC,Swift,Swift6}`) | Parse |
| A consumer with `from: "1.4.1"` on a local clone tagged `1.4.1` | `swift package resolve` resolves 1.4.1 (gate 3 for the manifest; not the real URL) |
| Not possible here | Building the library (UIKit), the Example, Carthage, CocoaPods |

The environment `cyldeallocblockexecutor-swift` (host `download.swift.org`) was created for this check.

**Example split, GitHub run 47269143294 (2026-12-04, branch `feat/spm-split-example`, every job green).** The Example now has its own project `CYLDeallocBlockExecutor-Example.xcodeproj`; `CYLDeallocBlockExecutor.xcodeproj` keeps only the framework target. The `Carthage` job built the scheme `CYLDeallocBlockExecutor-Framework` and its new step found **no `SourcePackages` folder** in Carthage's DerivedData; `SPM + Example build` built the Example from the new project. Carthage row 5 / 5, **total 96 / 100.** Open: metadata (2, not possible in SwiftPM), the CocoaPods `:tag` consumer (1), folding a section again (1). Merging the branch is the owner's; it was built on a CI runner only, not opened in Xcode by a person.

## macOS checks on the Example split (2026-12-05)

macOS 27.3, Xcode 27.2 (27B52), own iPhone 18 Pro simulator on iOS 27.2. Branch `feat/spm-split-example`; the code is that of `214cd46` (`0bd892e` adds only the task log).

| Check | Result |
| :-- | :-- |
| Example project, clean derived data, scheme `CYLDeallocBlockExecutor-Example` | Build succeeded; installed and launched |
| Example project file references | 18 checked. One does not exist on disk: `CYLDeallocBlockExecutor-Framework.framework`, a leftover product reference that no group or target lists. The build is not affected |
| Opening the project in the Xcode window, to look for missing-reference marks | **Not done**: the session cannot open the Xcode window. A person still has to |
| Framework project, scheme `CYLDeallocBlockExecutor-Framework`, iOS Simulator | Build succeeded |
| Expand a section, then fold it again, Liquid Glass and flat | Both fold back to three rows (screenshot below; `More` and `Less` also checked in the UI tree) |
| CocoaPods consumer, `:git` with `:tag => '1.4.0'`, CocoaPods 1.17.0, `use_frameworks!` | `pod install` and a simulator build of an app that imports the module and calls `cylWillDealloc(selfCallback:)` succeeded; not run. Between `1.4.0` and this branch the library sources are equal; the podspec differs in its version line only |
| Clean SwiftPM resolution on Xcode 26.x (`swift --version`, `du -sk repositories artifacts`, lottie-spm and rive-ios downloads) | **Not run**: this Mac has Xcode 27.2 only |

![Fold again, Liquid Glass and flat](https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/spm-example-fold-iphone18pro-ios27.2-0bd892e.png)

**Seen during the build:** the committed `Package.resolved` of the Example has no `lottie-spm` pin. Xcode 27.2 added it (4.6.1) and changed `originHash` while building. The file was left as committed.

**Lottie and Rive downloads on Swift 6.2 and older:** no owner decision is known. The CYLTabBarController session reports that it has not verified one, so none is recorded here.

**Rescore:** CocoaPods `:tag` consumer 5 / 5, run-time row 7 / 7: **total 98 / 100.** Open: metadata (2, not possible in SwiftPM). Not covered by the score: the Xcode window check and the Xcode 26.x measurement.

**Parity guard extended (2026-12-05).** `Tests/check-spm-podspec-parity.sh` also checks `summary`, `homepage`, `author`, `source` with `:tag => s.version`, and that the target folder tracks Swift files only (the podspec's glob and the target then take the same 8 files); the Swift check compares the language mode, not the tools version. Text checks only, no CocoaPods command. Five planted failures (platform 14, Swift 6, no summary, fixed tag, an extra `.h` file) each exit 1; `shellcheck` is clean. It still does not make CocoaPods parse the podspec. The T3 "Podspec validity" row was already 4 / 4; the total is unchanged (98).

## Answers from the CYLTabBarController session (2026-12-05)

Reported by that session from read-only checks; **not re-checked here**. They update the "Lottie and Rive downloads" note of the macOS checks above.

| Question | Answer |
| :-- | :-- |
| Lottie and Rive on Swift 6.2 and older | Standing decision of 2026-12-02: `Lottie` stays a default trait. A per-engine split or an empty default is not decided (their open owner decision D15) |
| Mirror 1.100.3 | Not published. Waits for their Mac checks and the owner's approval of the tag. Candidate `42b151f0`: Rive, PAG and SVGA off by default, `260adb69` (`CYL_FLATDESIGN_AVAILABLE` for Objective-C) included |
| Their requirement on this library | `CYLDeallocBlockExecutor-Swift` `from: "1.4.0"` (main repository and mirror 1.100.2). 1.4.1 resolves with no change on their side once **the mirror** has the tag `1.4.1` |
| `lottie-spm` | Expected with the default trait. Why the committed `Package.resolved` lacks it: not verified |
| Mini Program gap M11 | Fixed in `9dbcba25` on their pull request 824, not on their `master`; their Node test 8 / 8; no WeChat DevTools run |
| Is their CI or release waiting on this repository? | No |

Update 2026-12-06: "This library by `:path`, committed link `.example-packages/`" is now a folder reference to that link in the Example project; the tab bar reference names the trait `Lottie`, so that builds and `Package.resolved` keep Lottie.

**Correction and fix, T3 Carthage row (2026-12-06, owner's option A).** The row "after it none" above was wrong: the earlier check only searched Carthage's own cache folder. GitHub run 47620540477 (empty snapshot before, four new `SourcePackages` folders of about 920 MB inside `carthage build`) and a local run (192 to 196 folders) showed that Carthage lists every Xcode project it finds (`ProjectLocator.locate`, Carthage 0.40.0; it skips hidden folders, package contents, `Carthage/Checkouts` and submodules) and `xcodebuild -list` resolves each one's packages. Fix: the Example project is now `.examples/CYLDeallocBlockExecutor-Example.xcodeproj` (`projectDirPath = ".."`, so `$(SRCROOT)` is unchanged), TestDemo is `.examples/CYLTabBarControllerTestDemo`, the Objective-C consumer is `Tests/SPMConsumers/.ObjCApp`. Checked on a fresh clone: `carthage build` left every `SourcePackages/workspace-state.json` unchanged (184 folders before and after, none new). Example builds and launches (Lottie loaded, no `Conflicting identity`), TestDemo builds through the project and the workspace, `Tests/check-spm-consumers.sh` passes. Cost: Finder and Xcode's open dialog hide dot folders. Not applied: the `ci.yml` path and the failing Carthage step, which need workflow scope (`docs/todo/20261206/carthage-hidden-projects-ci.patch`); until then GitHub's `SPM + Example build` fails at the old path.

## Update (2026-12-09)

The "Still open" row of the 2026-12-02 update is closed:

| Item | Now |
| :-- | :-- |
| Gate 5, every dependent on one URL and a `from:` tag | Done: CYLTabBarController 1.101.1 and CYLSearchViewController `master` require `CYLDeallocBlockExecutor-Swift` `from: "1.4.0"` |
| Source mirror (C1) | Exists and is tagged with every release (`release.sh tag`); at `1.5.2` a full clone is 140 KB of history and a 116 KB checkout of 11 files |
| `COCOAPODS_TRUNK_TOKEN` | Not needed: trunk is read-only since 2026-12-02 and the Release workflow no longer publishes to it |

Also checked today: `pod lib lint` passes for 1.5.2, and an Objective-C app with `:tag => '1.5.2'` installs, builds and runs on iOS 17.5 (the dealloc block ran).

**Note from the CYLTabBarController session, 2026-12-04 (not re-measured here).** The Example depends on `CYLTabBarController-Swift` 1.100.2, which declares `lottie-spm` and `rive-ios` as top-level dependencies and gates only its targets by trait. Reported by that session (resolve-only, on Linux): with `traits: []` Swift 6.1.2 still fetched lottie-spm (93 MB), rive-ios (26 MB) and the binaries Lottie (208 MB) and RiveRuntime (505 MB); Swift 6.2.3 fetched the lottie-spm repository (93 MB); Swift 6.3.1 about 2.8 MB; Xcode 27.2 clean. So the download of the Example's packages depends on the toolchain, and the GitHub runner `macos-26` ships Xcode 26.x. Consequences for this document:

- The 111 MB that Carthage downloads (T3) may be this dependency, not the Example project layout; the Example split trial (`feat/spm-split-example`) measures that, because its Carthage job fails if any `SourcePackages` folder appears.
- An Xcode 26.x error "binary target 'Lottie' could not be mapped" is not reproduced by that session; send them `xcrun swift --version`, the resolved lottie-spm version, `du -sk repositories artifacts` and the verbose resolve log if it shows up in our CI.
- TODO (owner): the tag 1.100.2 is immutable; a structural fix (one package per engine, or an empty default trait) is the owner's decision for a later tag of CYLTabBarController-Swift.
