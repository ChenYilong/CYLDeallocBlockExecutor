# CYLDeallocBlockExecutor for Swift Package Manager (source mirror)

This repository is a **source mirror** of [ChenYilong/CYLDeallocBlockExecutor](https://github.com/ChenYilong/CYLDeallocBlockExecutor), made for
Swift Package Manager (SwiftPM). It holds `Package.swift`, the library sources in `CYLDeallocBlockExecutor/`, the `LICENSE` and the agent skills (`.agents/skills/`, `.claude-plugin/`), so adding it
to a project downloads well under a megabyte, not the whole repository. Do not edit it: every file is replaced when the mirror is synced
(`scripts/sync-swift-mirror.sh` in the source repository). Issues and pull requests belong to the source repository.

Latest sync: tag `@TAG@`, source commit `@SHA@`. Each tag here has the same files as the same tag of the source repository.

```swift
dependencies: [
    .package(url: "https://github.com/ChenYilong/CYLDeallocBlockExecutor-Swift.git", from: "@TAG@"),
],
targets: [
    .target(name: "YourApp", dependencies: [
        .product(name: "CYLDeallocBlockExecutor", package: "CYLDeallocBlockExecutor-Swift"),
    ]),
]
```

Use only one of the two URLs in a dependency graph (this mirror or the source repository), never both: SwiftPM would see two packages
with the same targets. CocoaPods, Carthage and Android keep using the source repository. iOS 15 or later is required.

## Integrate with the agent skills

The skill in `.agents/skills/` of this tag tells your coding agent how to integrate CYLDeallocBlockExecutor and keep to its rules. Use the same tag for the library and the skill.

1. **Install the skill (Claude Code):**

   ```sh
   claude plugin marketplace add ChenYilong/CYLDeallocBlockExecutor-Swift#@TAG@
   claude plugin install cyldeallocblockexecutor-skills@cyldeallocblockexecutor
   ```

   Restart the session. Other agents: copy `.agents/skills/cyl-dealloc-block-executor-integration` from the same tag into your project.
2. **Add the package** with the Swift snippet above (`from:` set to this tag) and set the deployment target to iOS 15 or later (`Package.swift` needs Swift tools 5.9, Xcode 15 or later).
3. **Ask the agent**, naming the skill (Claude Code shows it as `/cyldeallocblockexecutor-skills:cyl-dealloc-block-executor-integration`):

   | Task | Skill | Example request |
   | --- | --- | --- |
   | Replace `dealloc`, remove an observer when an object dies, run code on a lifecycle event without overriding it | `cyl-dealloc-block-executor-integration` | "Use cyl-dealloc-block-executor-integration: remove this observer when the object dies, with no `dealloc` override." |
4. **Update:** when you move to a new tag of the library, move the skill with it: `claude plugin marketplace update cyldeallocblockexecutor`, then `claude plugin update cyldeallocblockexecutor-skills@cyldeallocblockexecutor`.

The skill is guidance for an agent, written from reading the source (`docs/learn-codebase/` in the source repository); check what an agent does against the source repository's README.
