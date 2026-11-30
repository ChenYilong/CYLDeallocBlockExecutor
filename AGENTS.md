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

**Updated 2026-11-30 (owner): relaxed.** This replaces the bullets below that require the owner's authorization for every read outside the repository, including "Other instructions in this repository that need an outside file … also need this authorization", and the description of what the hook asks. The scope and the rest are unchanged.

- **One file outside the repository: no authorization needed.**
- **Two or more: ask the advisor first** whether the access is necessary. If the advisor agrees, read them; its consent is enough. If it says no, do not read them. **Only if the advisor cannot decide does the owner authorize.** A session or subagent without an advisor tool asks the owner. Another session or a subagent is not the advisor.
- **Count per task:** the distinct files outside the repository that a task needs. Reading them one at a time does not start the count again. A folder listing or a search over a folder counts as two or more.
- **Record an approval** before reading: add each path, one per line with a comment giving the task and reason, to `.claude/file-scope-approvals.local` (ignored by Git; it holds local paths, never commit it). An approval covers only those paths and that task: remove the lines when the task ends.
- **This rule covers reading.** Changing files outside the repository is not relaxed. The rules of Claude Code itself (permissions, sandbox, credentials) still apply.
- **What the hook checks now:** one outside path in a call passes without a prompt (the normal permission checks still apply; the hook never grants one). Two or more paths, or a folder, are denied unless each is listed in the approvals file. The file tools that change files still prompt the owner. The hook sees one call at a time, so the per-task count is the agent's duty, and it cannot tell who gave an approval: it only checks that one was written down.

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

## Example demos (tag: `example`)

Added 2026-11-30. For every example that shows a tag list or a CYLTabBar:

- Both show **Liquid Glass first**. A switch in the example changes them to flat and back; every launch starts with glass.
- The background of the tab bar's screens is a **two-color gradient**. The colors are the two main custom colors (background and foreground) of the iTerm2 profile in use on the development Mac.
- **Only a macOS session reads those colors.** A session on Windows asks a macOS session through a cross-session message and never guesses them.

Updated 2026-11-30; these replace the gradient bullet above where they differ:

- **Principle: light mode has a light base with dark text; dark mode has a dark base with light text.** The two backgrounds must be clearly different, so that components can be tested over both.
- **Dark:** the terminal profile colors above, kept as a dark base. **Light:** the two colors that cover the largest areas of the project's app icon, lightened to a pale base.
- The background **changes by itself** when the appearance changes, and **moves in waves**.
- No screen of the example forces an appearance.
- **Light colors (later on 2026-11-30, replaces the app icon colors above):** the pale mint to grey lavender of the owner's reference image, `#A6FFE8` to `#B8BACA`, from the top leading to the bottom trailing corner.

The full rule is in [`instructions.md`](instructions.md) ("Example tag: Liquid Glass first" and "light and dark backgrounds, moving waves") and the checklist in [`.agents/skills/cyl-example-demo/SKILL.md`](.agents/skills/cyl-example-demo/SKILL.md).

## References

| Tag | Reference | When to read it |
| :-- | :-- | :-- |
| `memory` | [`docs/learn-codebase/README.md`](docs/learn-codebase/README.md) | Required before running learn-codebase |
| `reply-greeting` | The section above | Every reply |
| `file-scope` | The section above | Before reading any file |
| `example` | [`.agents/skills/cyl-example-demo/SKILL.md`](.agents/skills/cyl-example-demo/SKILL.md) | Before adding or changing an example screen, its tag list, tab bar or background |
| `resources` | [`.agents/skills/cyl-resources/SKILL.md`](.agents/skills/cyl-resources/SKILL.md) | Before adding or changing an image or icon, or adding a port or example |
