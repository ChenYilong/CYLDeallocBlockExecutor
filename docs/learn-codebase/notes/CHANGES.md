# CHANGES: log of learn-codebase runs

Append-only. Never edit an old entry; add a new one at the end. Format and routine: [../README.md](../README.md), sections 1 and 5.

## 2026-12-16: layout migration (no new reading)

- **Mode:** none (a move). Commit read: none new; the moved notes describe `505d187` (Windows run of 2026-11-29) and `f935876` (macOS run of 2026-11-29). Not re-read, still unverified.
- **Done:** the two dated folders were moved with `git mv` into this folder and renamed to stable names (`README.md` of the Windows run became `report.md`; the numbered files became `notes-<area>-1.md`; the macOS run became `notes-macos-run-1.md`, `notes-findings-2.md`, `notes-recheck-1.md`, `notes-unverified-1.md`; both `probes/` folders were merged). Links inside the notes were updated; the notes' text was not changed.
- **claude-mem:** the new paths create new records once; the old records stay in the local database.
- **Skills changed:** added `cyl-dealloc-block-executor-integration` (the integrator skill; copied from the unmerged branch `docs/integrator-skill`, where it was `docs/skills/cyl-dealloc-block-executor-integration/SKILL.md`, then edited: mirror contents sentence, plugin install line). Verified in the code of this commit: `didEnterScreen`, `appDidBecomeActiveOnScreen`, `didTouchOutside`, `cylObserveScrolling(of:)`, `cylRefreshScreenState()`, `cylWillDealloc(key:callback:)`, `cylAddLifecycleCallback(for:timing:invokeOnce:key:)`, `cylCancelLifecycleCallback(key:)`, `cylPerformLifecycle`, iOS 15 and tools 5.9 in `Package.swift`. The other statements of that skill (sister projects, other platforms) were **not** re-verified in this run.
- **Mirror commit:** none yet (the first sync happens with the next release tag; owner item).
