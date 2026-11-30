# Agent rules for CYLDeallocBlockExecutor

Read [`instructions.md`](instructions.md) before reading or changing files. It holds the repository rules.

Every rule below has a tag. The final table lists the reference document of each tag.

## Memory (tag: `memory`)

- **Before running `/claude-mem:learn-codebase` (or any request to learn or re-read this codebase), read [`docs/learn-codebase/README.md`](docs/learn-codebase/README.md) in full.**
- It explains where to write the notes, how to configure `CLAUDE_MEM_MEMORY_WATCH_ROOTS` on a new computer, and how to remove private information before committing the notes.
- This repository is public: never write local paths, user names, e-mail addresses or credentials into the notes.

## Reply greeting (tag: `reply-greeting`)

- Start every reply with `Hi, <OS>/<project>:`, then answer.
- `<OS>` is the operating system of the session (`macOS`, `Windows`, `Linux`).
- `<project>` is the folder name of the Git project being worked on (the repository root), not the folder where the agent was launched. For this repository the greeting ends with `CYLDeallocBlockExecutor:`.

## File access scope (tag: `file-scope`)

- **By default, read only files inside this repository.**
- **The scope is the Git repository named in the reply greeting:** the `<project>` folder of the `reply-greeting` rule above, here `CYLDeallocBlockExecutor`. Its boundary is the repository root (`git rev-parse --show-toplevel`, run inside the project). The folder where the agent was launched does not widen it.
- **Reading anything outside that root requires the owner's authorization first.** Without it, do not read the file. This includes parent folders, sibling repositories and files elsewhere on the computer.
- The rule covers every way of reading: file tools, shell commands, searches, scripts, Git commands pointed at another directory, and work delegated to subagents. Do not follow a symbolic link that leads outside the root.
- To ask, name the path and say why it is needed. An authorization covers only the paths and the task the owner approved.
- Other instructions in this repository that need an outside file (for example the claude-mem settings in the `memory` guide) also need this authorization.
- **Enforcement:** [`.claude/hooks/file_scope.py`](.claude/hooks/file_scope.py), registered in [`.claude/settings.json`](.claude/settings.json), asks the owner before a file tool or a shell command reads outside the root. Approving that prompt is the authorization. It is active while this file has the `file-scope` tag. A session launched in a parent folder loads that folder's settings, so the hook must be registered there too.
- **The hook is not a security boundary.** For shell commands it sees only paths written in the command, not paths built at run time by variables, substitutions or programs, and it does not check other tools such as MCP servers. The rule above still applies to them.

## Resource images (tag: `resources`)

- **Every platform uses the same resource images. The iOS images are the source.** The app icon source is `Example/Assets.xcassets/AppIcon.appiconset`.
- When you add or change an image, copy the iOS version to every cross-platform port in the same task, and fix any difference you find. The ports are the top-level `Android`, `Flutter`, `ReactNative`, `HarmonyOS` and `MiniProgram` folders; this repository has no `CrossPlatform/` folder.
- Shared images go into the resource bundle of the core library. The core libraries use no images and have no resource bundle, so do not add one, or any image to a published package, without the owner's approval.
- The file list and checklist are in [`.agents/skills/cyl-resources/SKILL.md`](.agents/skills/cyl-resources/SKILL.md).

## References

| Tag | Reference | When to read it |
| :-- | :-- | :-- |
| `memory` | [`docs/learn-codebase/README.md`](docs/learn-codebase/README.md) | Required before running learn-codebase |
| `reply-greeting` | The section above | Every reply |
| `file-scope` | The section above | Before reading any file |
| `resources` | [`.agents/skills/cyl-resources/SKILL.md`](.agents/skills/cyl-resources/SKILL.md) | Before adding or changing an image or icon, or adding a port or example |
