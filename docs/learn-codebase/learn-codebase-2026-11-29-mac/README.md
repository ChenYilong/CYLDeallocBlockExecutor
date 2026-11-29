> **Not reviewed.** AI-generated notes on commit `f935876`; the maintainer has not checked them. Of the findings, only what is marked reproduced / `[probe]` was reproduced by running code; `[read]`, `[doc]` and `[unverified]` statements were not run.

> **Update 2026-11-30 (parts are outdated).** Commits of PR #35, now in the same branch as these notes, changed code after the commit described here. By that PR's task-log entries in `docs/Lifecycle-Callbacks.md`: **fixed:** F2 (Android, Flutter, React Native, HarmonyOS, Mini Program; iOS parity still open), F4, F5, F6, F9, F10. **Documentation or comments only:** F1, F3, F7, F11 (behavior unchanged), F12, F15, F16, part of F13. **Left open by that PR:** F8, F14, F17. This list comes from the task log; the findings were not re-run.

# learn-codebase on macOS, 2026-11-29

A second run, on top of the [Windows run](../learn-codebase-2026-11-29/README.md) of `505d187`. This folder holds only what is new: test runs, new findings and a re-check. For architecture, per-platform notes and the API index, read the Windows folder.

**Start with:** 01 (new findings).

| File | Contents |
|---|---|
| 01-new-findings.md | M1 to M3 (new, reproduced) and what was reproduced of older items |
| 02-recheck-f1-f17.md | The older findings against `f935876` |
| 03-unverified.md | Items that were not run |
| probes/ | The temporary probe code used for the reproductions |

## Source coverage
The same 133 source files as in the Windows `file-inventory.tsv` were read in full. Between `505d187` and `f935876`, apart from the notes folder, only `AGENTS.md`, `CLAUDE.md`, `docs/Lifecycle-Callbacks.md` and `instructions.md` changed, so source line numbers still apply. Other docs and config files were not re-read in full in this run.

## What was run
Tests ran on a clean `git archive` export of `f935876` on an APFS disk, on macOS 27.3 with Xcode 27.2.

| Check | Result |
|---|---|
| iOS lifecycle tests, Debug, new iOS 27.2 simulator (iPhone 18 Pro type) | 89 / 89 in each of the two launches |
| iOS lifecycle tests, Release, same simulator | 89 / 89 in each of the two launches |
| Android core (JDK 17, Gradle 8.14.3) | 41 / 41 |
| Android binding, Robolectric (same tools) | 12 / 12 |
| Flutter 3.47.9: `flutter test` | 43 / 43 |
| Flutter 3.47.9: `flutter analyze` | no issues |
| React Native Node suite (Node 22.23.4) | 56 / 56 |
| HarmonyOS Node suite | 47 / 47 |
| Mini Program Node suite | 65 / 65 |

**Not run:** `pod lib lint`, the Swift package, Carthage and Example builds, TypeScript type checks, any example app, any physical device, WeChat DevTools, any HarmonyOS build.

## Setup notes for the next run
- `flutter pub get` needs network access to pub.dev.
- With Flutter 3.47.9, `flutter pub get` rewrites two tracked files: it adds an exclude entry to `Flutter/analysis_options.yaml` (`build/**`) and to `Flutter/example/analysis_options.yaml` (`ios/**`). `flutter analyze` in this run used the rewritten files, in the scratch export.
- Robolectric creates a lock file in the home folder; a sandbox that forbids this fails all 12 binding tests.
- For Android, see M3.
