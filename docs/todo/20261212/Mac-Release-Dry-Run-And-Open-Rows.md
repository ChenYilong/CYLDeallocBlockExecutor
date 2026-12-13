# Hand-over to a macOS session: release dry run, iOS part (2026-12-12)

From the Windows session of this repository, on the owner's order of 2026-12-12 (task log: `docs/Lifecycle-Callbacks.md`, "continue the open points on Windows, dry-run the release scripts"). The owner's rule for this task: test in the local environment, iOS on the macOS machine and everything else on the Windows machine; do not wait for CI results. The Windows session cannot message a session on another machine, so this file is the hand-over.

Commit under test: `master` `4f56bab`, `s.version` 1.5.2 (tag 1.5.2 exists in the main repository and in the mirror, for source commit `bcb07a6`).

## Done on Windows (2026-12-12)

| Step | Result |
| :-- | :-- |
| `sh scripts/release.sh version` | 1.5.2 |
| `sh scripts/release.sh check-tag 1.5.2` | exit 0 |
| `sh scripts/release.sh check-tags 1.5.2` | exit 0: both repositories, same source commit |
| `bash scripts/publish-platforms.sh react-native 1.5.2` | exit 0, 11 files, 21 relative imports, none missing |
| `bash scripts/publish-platforms.sh mini-program 1.5.2` | exit 0, 15 files |
| `bash scripts/publish-platforms.sh flutter 1.5.2` | exit 0, 0 warnings |
| `bash scripts/publish-platforms.sh android 1.5.2` | first exit 127 (`zip: command not found` in Git Bash, after a successful Gradle build); fixed on the branch `win/continue-todo-1212` (falls back to the JDK's `jar`); then exit 0, 50 files, no `maven-metadata.xml` and no `META-INF` in the bundle |
| `bash scripts/publish-platforms.sh harmonyos 1.5.2` | prints the manual steps |

Nothing was uploaded, tagged or released.

## For the macOS session (needs Xcode; not runnable on Windows)

Run on a fresh clone on APFS, with your own simulator (`instructions.md`, "Simulator rules"). These only read and build; none of them tags or uploads.

1. `sh scripts/release.sh spm 1.5.2`: the manifest loads; Debug and Release build for simulator and device.
2. `sh scripts/release.sh verify-spm 1.5.2`: cold consumers with `exact: 1.5.2`, main repository and mirror.
3. `RELEASE_REF=1.5.2 sh scripts/release.sh xcframework`: builds `build/CYLDeallocBlockExecutor.xcframework.zip`; do not upload it.
4. `bash scripts/publish-platforms.sh android 1.5.2` on the branch `win/continue-todo-1212`: the `zip` path of the changed lines still makes a bundle of 50 files (macOS has `zip`; Windows took the `jar` path).
5. `bash Tests/run-local-ci.sh <head of win/continue-todo-1212>`: the branch changes one script and documents.

Do not run `release.sh tag`, `github-release`, `mirror` or `publish`, and nothing with `--publish`: those are the owner's.

Report: one line per step with its exit code, the macOS and Xcode versions, in the task log entry of 2026-12-12 or as a comment on the pull request of the branch.

## The owner's line about integrators

"集成方自己测试，只保留编译检查，不跑上面这完整套件" (integrators test for themselves: keep only the compile check, do not run the full suite). The Windows session read it as: a session of a repository that integrates this library (for example CYLTabBarController) only checks that it compiles against this library; it is not asked to run this repository's test batch. No CI job was removed or changed because of it. If the owner meant a change to `ci.yml`, that is still open.
