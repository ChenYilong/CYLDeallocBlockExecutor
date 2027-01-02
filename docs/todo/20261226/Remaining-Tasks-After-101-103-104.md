# Remaining tasks after pull requests 101, 103, 104 and 106

This is the one list for the remaining tasks. It is tracked on the branch `ChenYilong/remaining-tasks-after-105` and its draft pull request.

Merged: pull request 104 as `c618a77`, 101 as `3c43271`, 103 as `de89306`, 106 as `381fda6`, 105 as `b2c23d8`. The tree of `de89306` had a green run: 51877433489 on `4af2f9f`, `Lifecycle tests (release)` and `(debug)` included.

**Where:** **Mac** = can be done on this Mac. **Mac, push** = needs a push. **Mac, owner** = can run on this Mac after an owner decision or approval. **Win** = a Windows session. **Device** = a real device or hardware. **Owner** = only the owner.

Simulator runtimes on this Mac: iOS 17.5, 26.1 to 26.5, 27.0 to 27.2. iOS 15.0 is unavailable on this macOS; no 16 or 18 runtime is installed.

## Code and test tasks

- [x] **[Mac, push]** B1. `runWebPageConnectionLossTests` waits with the same 20 s limit (`webPageWait { server.port != 0 }`, `Tests/LifecycleTests/main.swift`) and takes the first `await`, the situation that failed on a hosted runner. Check it, and whether it relates to the unexplained "connection closed after the commit" failures [PR 103 comment] Done 2026-12-26: a missing port is now its own failed check (seen failing with the listener not started). On an iOS 27.2 simulator, load average about 300, the port took 5.8 and 6.2 s of the 20 s. A missing port would fail both the "closed" and the "reset" checks, so it does not explain the recorded failures of one of them; their cause is still unknown. Not run on 17.5 by itself.
- [x] **[Mac, push]** B2. The test script summary drops the first launch's failed check when the second launch crashes [PR 103 comment] Done 2026-12-26: a launch that dies no longer hides the failed checks of the others (`Tests/test-local-ci-scripts.sh`, red first).
- [x] **[Mac, push]** B3. `free-ram-macos.sh --help` prints code lines (`set -u`, `HERE=`, `DRY_RUN=1`) [PR 103 body] Done 2026-12-26: `--help` prints the header comment only (same test script, red first).
- [x] **[Mac, push]** B4. Three relative links in `docs/Lifecycle-Callbacks.md` are broken on `master` [PR 103 body] Done 2026-12-26: the three links are fixed, and the script tests check the links of the task log.
- [ ] **[Mac, owner]** B5. Decide, then fix and document: a `didEnterScreen` block added while the view is on screen runs at once only if the view was not tracked before. Related behaviour change against 1.6.x for global screen observers [PR 101 body]
- [ ] **[Mac, owner]** B6. Question: a view moved to another scroll view within one window hears neither [PR 101]
- [ ] **[Mac, owner]** B7. Question: a view that returns during a drag hears the end without the beginning [PR 101]
- [ ] **[Mac, owner]** B8. Question: a view controller keeps its subscription to an earlier content scroll view [PR 101]
- [x] **[Mac, push]** B9. Older, not fixed: an owner whose `-class` reads a gone weak variable can end the process when a dealloc observer exists or the log is on [PR 101] Done 2026-12-26: the teardown does not run `-class` any more (check seen failing first; iOS 27.2 simulator). The crash itself was not reproduced.
- [x] **[Mac, push]** B10. Older, not fixed: forwards have no cycle guard (documented only) [PR 101] Done 2026-12-26 on iOS: a delivery ends at an object already on its chain (checks seen killing the process first; iOS 27.2 simulator). The other ports were not looked at.
- [x] **[Mac (test), no change planned]** B11. Untested case from a resolved Gitar thread: an owner changed to a root class without `-class` after a block was added. `setWeakObject` also has no `tornDown` check; no public call reaches it [PR 101 threads] Closed 2026-12-26 without a test: the teardown does not call `-class` any more (B9), and `setWeakObject` still has no public path.
- [x] **[Mac, push]** B12. 7 SonarCloud issues reported on PR 101 (empty closures and class in the test program, one URI, one deprecated type). The gate passes [PR 101 SonarCloud comment] Done 2026-12-26: six of the seven are fixed or marked in the test program; the deprecated type (`CYLWeakObjectContainer.swift`) stays on purpose. SonarCloud has not analysed the change yet; `master` has 92 open issues in all.
- [x] **[Mac, push]** B13. Lint limit: the lock rule reads only `defer { lock.unlock() }` and listed collection names [PR 104 body] Done 2026-12-26 in part: the plain `unlock()` form is covered (sample seen missed by the old rule; the reports on `232b2f5` and `9c5dc7e` stay 16 and 9). The collection names are still a list.

- [x] **[Mac]** B13 (rest). The lock lint rule still works from a list of collection names; the plain `unlock()` part is done [PR 104 body] Done 2026-12-29: the rule has no name list; one commented suppression (a map of names and numbers). The new sample was missed by the old rule.

Not a task: three `takeUnretainedValue` lint suppressions remain (one associated value, two shared application).

## Test and verification gaps

- [ ] **[Mac (watch CI)]** C1. The background release check passed on a hosted runner with `destroy 0.05 s`, so PR 103's fix has not yet run there under the first-navigation stall it was written for [PR 103 comment on `4af2f9f`] Checked 2026-12-29: run 52240921568 attempt 2 passed with `destroy 0.05 s` in all four background release checks, so the stall still has not occurred there. Read again 2026-12-29: all 20 hosted launches in five successful runs show `destroy 0.05 s`. Read again 2027-01-03: six more hosted lifecycle jobs (12 launches) of `master` runs 53115968316, 53208215614 and 53224919266 show `destroy 0.05 s`.
- [ ] **[Mac]** C3. Unexplained one-off failures, no `master` baseline: "real loads and goBack are navigations" (17.5 Debug); two 17.5 Debug runs on `2468dc9`; "connection reset after the commit" once on 27.2 Release [PR 101 comments, task log] Run again 2026-12-26: not reproduced. 6 more Debug runs on iOS 17.5 passed 339 of 339 in both launches (load average 400 to 810), as did the 26.x and 17.5 runs of C5. The cause stays unknown. Run again 2026-12-29: not reproduced. 12 Debug runs on iOS 17.5 and 8 Release runs on iOS 27.2 all passed (load average 12 to 500). Neither failure kept the check's detail text, so the cause cannot be read from the records. Changed 2027-01-03: the runner already prints the detail of a failed check, but a web page wait that reached its 20 s limit returned silently, so a stall looked like a wrong result. Such a wait is now a failed check with its line (seen failing with a 0.001 s limit; iOS 17.5 Debug passed with the real limit). The cause of the old failures is still unknown.
- [x] **[Mac]** C4. The crash check was seen to fail without the fix only on 27.2 Release, not on 17.5; the lazy-description half of one fix has no failing check [review of PR 101] Done 2026-12-26: the current test program against the library of `2468dc9` on iOS 17.5 dies in all seven counted-owner launches, Debug and Release. The lazy half no longer has a crash to show: the teardown does not run `-class` any more (B9).
- [x] **[Mac]** C5. Run the lifecycle and web view tests on the installed iOS 26.x runtimes Done 2026-12-26: 339 checks passed, both launches, Debug and Release, on iOS 26.1, 26.3, 26.4, 26.5 and 17.5 simulators (load average 370 to 990).
- [ ] **[Mac, owner]** C6. iOS 16 (and 18) run: the runtime download needs the owner's approval
- [ ] **[Device]** C7. iOS 15 run: the runtime is unavailable on this macOS
- [ ] **[Device (an unreachable-address probe: Mac)]** C8. iOS `WKWebView` error -1009 (offline) and a network change during a load; no probe of an unreachable address was run. This Mac's network must not be switched off Probe done 2026-12-26 (iOS 17.5 simulator, real `WKWebView`): `192.0.2.1` fails with -1001 and an unknown host with -1003, and the library reports `webPageDidFail` with that code. -1009 and a network change still need a device.
- [ ] **[Mac, owner; Win]** C9. `--yes` / `-Yes` of the Free-RAM scripts never run after the move; it closes applications
- [ ] **[Win]** C10. The Windows dry run of `Free-RAM.ps1` skipped the DevTools, watchman, Gradle and emulator steps because of a lock [PR 103 body]
- [ ] **[Win]** C11. Android web view: a failure before its start was never produced [PR 101]
- [ ] **[Win]** C12. `LifecycleRegistry.of` on the Android emulator: the first call after a mass collection and registry creation not measured (inside a ticked row of PR 101)
- [ ] **[Device (parts on a simulator: Mac)]** C13. iOS device checks, hand-over row 6: `didTouchOutside`, `appDidBecomeActiveOnScreen`, badge pause, Rive Loop ON [PR 101]
- [ ] **[Win or Device]** C14. React Native on HarmonyOS: run it and check `typeof WeakRef` and that `memoryWarning` arrives. The code now checks for `WeakRef` and falls back when it is missing, so the older task-log note of a `new WeakRef` without fallback is out of date; no RNOH run exists [PR 101; task log]
- [ ] **[Win or Device]** C15. HarmonyOS adaptation assessment (stretch run), memory level through DevEco Profiler, arm64 emulator [PR 101]
- [ ] **[Device]** C16. Real devices: iOS, Android, HarmonyOS [PR 101; `docs/todo/20261201`]
- [ ] **[Mac, owner]** C17. Re-read the six learn-codebase notes; needs the claude-mem worker setup [PR 101]

## Lint follow-ups (pull request 106)

- [x] **[Mac]** F1. No linter for Java or Objective-C++ (no such file yet; the run stops if a Java file appears), nor for the WXML, WXSS and Python files [PR 106 body] Done 2026-12-29: ruff lints Python and `Tests/lint-markup.mjs` checks the structure of WXML and WXSS. There is still no Java or Objective-C++ file; either one now stops the run.
- [x] **[Mac]** F2. `HarmonyOS/entry/src/main/ets/pages/Index.ets` (ArkUI `struct`) is not linted; DevEco `codelinter` was not run and is not wired [PR 106 body] Done 2026-12-29 for local CI: `Tests/lint-arkui.mjs` runs DevEco `codelinter` on every `.ets` file. GitHub runners have no DevEco Studio, so GitHub CI does not check them.
- [x] **[Mac]** F3. Flutter is pinned by framework revision, not by an archive digest [PR 106 body] Done 2026-12-29: the jobs `flutter` and `build` of `ci.yml` and the job `pub-dev` of `publish-platforms.yml` install Flutter with `Tests/install-flutter.sh`, which checks the archive against the digests of `lint/profile.json`. The job `pub-dev` has not run on a runner; it first will at the next release tag.
- [x] **[Mac]** F4. detekt runs without type resolution; Dart uses `dart analyze` because `custom_lint` is archived [PR 106 body] Checked 2026-12-29: none of the enabled detekt rules needs type resolution, so adding a classpath to `ci.yml` would change no finding. Closed 2026-12-29 with no change: a rule that needs type resolution (tried: `UnsafeCast`) reports nothing on its bad sample, so the lint run fails rather than carry it silently. `dart analyze` stays.
- [x] **[Mac]** F5. Warnings are reported, not gated: the description counted 21 in SwiftLint and 103 in ESLint (TypeScript) [PR 106 body] Done 2026-12-29: `gate.max_warnings` of `lint/profile.json` holds the count of each rule (TypeScript 32 + 71, SwiftLint 22), and a run with more fails. The existing warnings are not fixed.
- [x] **[Mac]** F6. SonarCloud lists 2 open issues in `Tests/test-lint-annotations.mjs` (`javascript:S7758` line 15, `javascript:S8786` line 18); the gate passes [PR 106 SonarCloud analysis, read 2026-12-29] Done 2026-12-29: both changed; SonarCloud analysed `0697a70` and lists neither.

## Owner decisions and owner-only actions

- [ ] **[Owner]** D1. **Release:** the crash fix `0f04f51` (Core Foundation and libdispatch owners) is on `master` and not released; 1.6.0 and 1.6.1 have the crash. A release also carries the iOS and Android behaviour changes in the changelog. Decide version and time.
- [ ] **[Owner]** D2. Decide whether the weak object container rows join the scored table.
- [ ] **[Owner]** D3. Decide: defer the page leave to `didCommit`, or keep it.
- [ ] **[Owner]** D4. Decide: lifecycle blocks and custom blocks share one key space on iOS.
- [ ] **[Owner]** D5. Decide on the 1.5.1 deployment in the Central Portal.
- [ ] **[Owner]** D6. `npm deprecate` the old package name; checked today, it has no notice.
- [ ] **[Owner]** D7. A trusted publisher for the two npm packages.
- [ ] **[Owner]** D8. Publish the HarmonyOS package on ohpm by hand.
- [ ] **[Owner]** D9. Update the description of the mirror `CYLDeallocBlockExecutor-Swift`.
- [ ] **[Owner]** D10. Flutter example: application ID and release signing before any store build.
- [ ] **[Owner]** D11. Record the `scripts/release.sh tag` write check with `gh`-only credentials.
- [ ] **[Owner]** D12. Merge of five Android search libraries: blocked on owner decisions, not started.
- [ ] **[Owner]** D13. Protect `master` and choose required checks; verified today: not protected.
- [ ] **[Owner]** D14. Lint report, "Steps for the owner": check the SonarCloud and Gitar plans; optionally a custom SonarCloud profile and Gitar review hints or rules. Payment and settings are the owner's; the report recommends not paying.

## From older hand-over documents

Status is as written in the source. **Unverified** items may have been done since.

- [ ] **[Mac, owner (workflow change)]** E1. No CI job checks that Lottie is linked [task log, 2026-12-06] Status: checked today: `ci.yml` has no mention of Lottie.
- [ ] **[Owner]** E2. The Release workflow run of tag 1.5.3 was cancelled, so 1.5.3 has no GitHub Release [task log] Status: checked today: no 1.5.3 release is listed. 1.6.0 and 1.6.1 are released.
- [x] **[Mac, push]** E3. `Tests/SPMConsumers/.ObjCApp` has no scene life cycle and exits at launch on iOS 27 [`docs/todo/20261201`] Done 2026-12-26: the app has a scene delegate; on an iOS 27.2 simulator it exited at launch before and stays running with its dealloc block run after. CI only builds it.
- [x] **[Mac]** E4. Landscape Example UI; system launch screen; Flutter and React Native iOS launch screens [same] Status: unverified. Done 2026-12-29 on iOS 27.2 simulators: in landscape the sensor housing covered the left edge of the Home tag list, now pinned to the safe area; the Log tab needed nothing. The Example, Flutter and React Native launch pictures show on a cold launch.
- [ ] **[Mac]** E5. React Native example's first page with Metro running; plus-button animation and a tab selected while paused [same] Status: unverified. Checked 2026-12-29: the React Native first page renders with Metro running (iOS 27.2 simulator). The plus button item is CYLTabBarController's tab animation ([Cross-Platform-API](../../Cross-Platform-API.md), round 19); this repository's apps have no plus button, so it needs that project's example. Read again 2027-01-03: what is left needs the example of CYLTabBarController, another repository, so it is not done from here.
- [x] **[Mac]** E6. Verify the two HarmonyOS lock files on macOS [same] Done 2026-12-26: `ohpm install --all` (6.0.1, DevEco Studio) in a copy left both lock files unchanged.
- [ ] **[Win]** E7. Android launch layout below Android 12 [same] Status: unverified.
- [ ] **[Owner]** E8. Is a 2.0.0 line still planned; event-name constants for consumers; LICENSE copyright line [same] Status: unverified.
- [ ] **[Owner]** E9. `CYLTabBarControllerTestDemo` commits two users' `xcuserdata`; delete merged and superseded branches [same] Status: unverified.
- [ ] **[Mac, owner]** E10. Claude plugin install from the mirror, never tried (changes the owner's plugin settings) [task log] Status: unverified.
- [x] **[Mac]** E11. Cycles of lifecycle forwards on the other ports (Android, Flutter, React Native, HarmonyOS, Mini Program): B10 fixed iOS only, the others were not looked at. Done 2026-12-29: all five ports overflowed the stack; each now ends a delivery at a registry already on its chain, with a test seen failing first.
- [x] **[Mac, push]** E12. The link check of the task log runs in the `shellcheck` job only, so a documents-only push can break a link and stay green. Done 2026-12-29: the check is `Tests/check-doc-links.sh`, which the job `changes` also runs for a documents-only head.
