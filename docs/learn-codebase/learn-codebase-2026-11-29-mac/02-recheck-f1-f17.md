> **Not reviewed.** AI-generated notes on commit `f935876`; the maintainer has not checked them. Of the findings, only what is marked reproduced / `[probe]` was reproduced by running code; `[read]`, `[doc]` and `[unverified]` statements were not run.

> **Update 2026-11-30 (parts are outdated).** Commits of PR #35, now in the same branch as these notes, changed code after the commit described here. By that PR's task-log entries in `docs/Lifecycle-Callbacks.md`: **fixed:** F2 (Android, Flutter, React Native, HarmonyOS, Mini Program; iOS parity still open), F4, F5, F6, F9, F10. **Documentation or comments only:** F1, F3, F7, F11 (behavior unchanged), F12, F15, F16, part of F13. **Left open by that PR:** F8, F14, F17. This list comes from the task log; the findings were not re-run.

# Re-check of F1 to F17
Findings: [Windows 09-findings.md](../learn-codebase-2026-11-29/09-findings.md). The cited source files are unchanged since `505d187`. "Still present" means the cited code or text was found again at `f935876`; it does not mean the behaviour was run.

| ID | State at f935876 | Evidence level now |
|---|---|---|
| F1 | still present | as before (probe on Mini Program only; not rerun) |
| F2 | still present | as before (probe on Mini Program only; not rerun) |
| F3 | still present | as before (probe not rerun) |
| F4 | still present | read only |
| F5 | source unchanged | read only |
| F6 | still present | read only |
| F7 | still present. The cited rule moved from `docs/Lifecycle-Callbacks.md:282` to `:334` | read only |
| F8 | still present | **reproduced on iOS** (see 01) |
| F9 | still present | read only |
| F10 | still present | unverified |
| F11 | still present | read only |
| F12 | still present | read only |
| F13 | spot-checked rows still present: example README "no ios/ folder", HarmonyOS "never built with hvigor", `HarmonyOS/package.json` main, the `detach()` comment, the LICENSE line, the CI comment. The other rows were not re-checked. The `Lifecycle-Callbacks.md:52` citation did not move | read only |
| F14 | still present | read only (no launch failed in this run) |
| F15 | still present | read only |
| F16 | both stale-branch lines still present; installs and the commit distance were not re-checked | read only |
| F17 | still present. The cited rule moved from `docs/Lifecycle-Callbacks.md:291` to `:343` | read only |
