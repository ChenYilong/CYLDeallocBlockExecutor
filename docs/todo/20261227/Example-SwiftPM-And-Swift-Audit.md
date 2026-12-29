# Instruction files and iOS Example: SwiftPM and Swift audit (2026-12-27)

Platform: iOS. Audited commit: `de89306` (`master`).

## Request (session IDs and local paths removed)

> Owner request, in two parts.
>
> PART A, agent instruction files. Locate the instruction files of this project: root CLAUDE.md and AGENTS.md, docs/instructions/, the skills (.agents/skills/ and any .claude/skills/), docs/learn-codebase/. Confirm each file category; give a platform label (iOS, Android, Flutter, React Native, HarmonyOS, Mini Program, macOS, Windows, CI/CD, release, lint) only when the content matches it. Any agent Claude file over 200 lines goes into docs/instructions/ with a pointer left behind. docs/learn-codebase/README.md must exist, written entirely in English; create it if missing. PR 107 already moved the skill bodies and the learn-codebase guide into docs/instructions/. Do not redo that work: check master plus PR 107 with wc -l, confirm the categories, and report any file still over 200 lines. Only edit files for Part A if they are still over the limit on master.
>
> PART B, the iOS Example. Delete all Podfiles and their associated files (Podfile.lock, Pods references, xcconfig glue for CocoaPods). Remove all Objective-C code from the Example and convert it to Swift. The Example in the root directory must use SPM integration. All Xcode project files, including the Xcode workspace, must use SPM. If SPM cannot be used for a workspace, consider removing the workspace file and say why in the PR. SCOPE: only the Example and the Xcode projects that build it (the Example in Example/ and .examples/, and any project file that references them). The library sources under CYLDeallocBlockExecutor/ are Objective-C and must NOT be converted; if a step would touch them, stop that step and report. Keep behavior: the Example must still build and run on the simulator with the same screens.

## TODO

- [x] Part A: line counts on `master` and on pull request 107.
- [x] Part B: search for Podfiles, CocoaPods references and Objective-C in the Example projects.
- [x] Build TestDemo through its workspace.
- [x] Build TestDemo through its project.
- [x] Delete the two tracked Xcode state files that still name `Pods/` paths.
- [x] The Example on an iOS 27.2 simulator (built from `de89306`): home tag list, fold, long-press popover, tag tap to the Log tab, flat and glass, light and dark.

Local and GitHub CI results: the comment on pull request 109.

## Result

**Part B needed two file deletions.** `master` already met the rest:

- `Example/` and `.examples/` hold no Podfile, no `Podfile.lock`, no `.xcconfig`, no Objective-C file and no bridging header. Their project files have no `Pods` reference.
- Both Example projects take remote packages through SwiftPM.
- Deleted here: the two `UserInterfaceState.xcuserstate` files under `TestDemo.xcworkspace/xcuserdata/`. They were tracked per-user Xcode state that still named files under `Pods/`.
- `Podfile` and `Podfile.lock` were deleted in `f58efa5`, `CYLTabBarControllerTestDemo/Podfile` in `6c8db5f`. The projects moved to `.examples/` in `b29de16`.
- `TestDemo.xcworkspace` stays: it builds with SwiftPM.

Kept on purpose, outside the scope:

- `ReactNative/example/ios/Podfile` and its `Pods` references: React Native stays on CocoaPods (owner, 2026-12-04).
- `Tests/SPMConsumers/.ObjCApp` and the Objective-C compatibility tests: they test Objective-C consumers.
- `CYLDeallocBlockExecutor.xcodeproj` (the Carthage framework project). Its `project.xcworkspace/contents.xcworkspacedata` names an absolute path of an old computer; not changed here.

**Part A: no edit.** On `master` the only agent guide over 200 lines is `docs/learn-codebase/README.md` (402). Pull request 107 moves it to `docs/instructions/learn-codebase.md` (404 lines) and leaves a 21-line pointer.
