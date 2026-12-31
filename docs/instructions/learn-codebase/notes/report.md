> **Not reviewed.** AI-generated notes on commit `505d187`; the maintainer has not checked them. Of the findings, only what is marked reproduced / `[probe]` was reproduced by running code; `[read]`, `[doc]` and `[unverified]` statements were not run.

> **Update 2026-11-30 (parts are outdated).** Commits of PR #35, now in the same branch as these notes, changed code after the commit described here. By that PR's task-log entries in `docs/Lifecycle-Callbacks.md`: **fixed:** F2 (Android, Flutter, React Native, HarmonyOS, Mini Program; iOS parity still open), F4, F5, F6, F9, F10. **Documentation or comments only:** F1, F3, F7, F11 (behavior unchanged), F12, F15, F16, part of F13. **Left open by that PR:** F8, F14, F17. This list comes from the task log; the findings were not re-run.

# CYLDeallocBlockExecutor: codebase knowledge export
Produced by `/claude-mem:learn-codebase` on 2026-11-29 (Windows), in two passes. Branch `test/miniprogram-devtools-windows` at `505d187`. The reading pass changed no repo file. The notes were first written outside the repository and moved to `docs/learn-codebase/` on 2026-11-29. The folder moved to `docs/instructions/learn-codebase/` on 2026-12-31 in PR 114.

These notes are a snapshot of that commit. Most findings come from reading the code and have not been reviewed or reproduced; check the code before acting on one.

## What the library is
Lifecycle and teardown ("dealloc") blocks for any object. iOS (Swift, 1.4.0, iOS 15+) is the reference. Ports: Android, Flutter, HarmonyOS, React Native, WeChat Mini Program.

**Start with:** 01 (design), then 09 (findings).

## Files
| File | Contents |
|---|---|
| notes-architecture-1.md | Shared registry rules, delivery order, timings, events |
| notes-ios-1.md | iOS (Swift) |
| notes-android-1.md | Android: core and binding |
| notes-flutter-1.md | Flutter |
| notes-harmonyos-1.md | HarmonyOS |
| notes-react-native-1.md | React Native |
| notes-miniprogram-1.md | WeChat Mini Program |
| notes-cross-platform-1.md | Event sources and behaviour differences |
| notes-findings-1.md | F1 to F17: bugs, risks and doc drift, with evidence level; revised in pass two |
| notes-tests-1.md | Test names with line numbers |
| notes-build-ci-1.md | Build, CI, scripts, workarounds, test handoff |
| notes-repo-rules-1.md | Working, commit and naming rules |
| notes-design-history-1.md | Requests, designs v1 to v5, bugs found on real runs and their lessons |
| notes-evidence-1.md | What has run on devices, score history, tooling facts |
| notes-examples-1.md | Example apps, demos and test harnesses |
| notes-config-1.md | Versions, project and manifest settings, leftovers |
| notes-api-index-1.md | Declarations in each library source file, with line numbers |
| file-inventory.tsv | The 133 source files with size and line count |
| file-inventory-all.tsv | All 371 tracked files with read status |
| probes/ | Two reproduction scripts and their output |

## Coverage of the 371 tracked files
| Category | Files | Status |
|---|---|---|
| Source | 133 | read in full |
| Docs (Markdown) | 18 | read in full (pass two finished them) |
| Config and manifests | 87 | read in full (pass two) |
| Generated (project files, per-user Xcode data, storyboards, asset catalogs, Gradle wrapper scripts) | 33 | skipped on purpose; only key settings pulled from the project.pbxproj files |
| Binaries (images, jars, keystore and so on) | 100 | not opened, screenshots included |

Not covered: other branches and git history beyond the recent log, GitHub issues and PRs online, and the CYLTabBarController repository.

## What was run
| Check | Result on 2026-11-29 (Node v22.23.5, pass one) |
|---|---|
| React Native Node suite | 56 / 56 pass |
| HarmonyOS Node suite | 47 / 47 pass |
| Mini Program Node suite | 65 / 65 pass |
| Two probes | see probes/ (the teardown-cancel probe shows behaviour that matches the iOS doc, see F1) |

**Not run:** iOS, Android and Flutter tests, any device, simulator or WeChat DevTools run.

## Evidence labels
- **[probe]** reproduced by running code. **[read]** follows from source or docs, not executed. **[unverified]** depends on platform behaviour not checked. **[doc]** a repo document says so; not re-checked.
