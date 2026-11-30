# The file-scope hook in `.claude/settings.json`

**Decision (owner, 2026-11-30): keep it** in the public repository and document it here.

## What it does

`.claude/settings.json` registers [`.claude/hooks/file_scope.py`](../.claude/hooks/file_scope.py) as a Claude Code `PreToolUse` hook for `Read`, `Edit`, `MultiEdit`, `NotebookEdit`, `Grep`, `Glob` and `Bash`. It runs `/usr/bin/python3 -I` with a 10 second timeout. When a call names a path outside the Git repository of the current working directory, it asks the user to approve the call. It does not deny anything by itself. It applies the `file-scope` rule of [`AGENTS.md`](../AGENTS.md) and is active only while that file has the tag. It only affects people who use Claude Code in this repository; it is not part of the library.

## Limits

- It is not a security boundary.
- For shell commands it sees only paths written in the command, not paths built at run time. Paths under system and toolchain folders are skipped for shell commands.
- Other tools, such as MCP servers and web tools, are not checked.
- If the script raises an error while checking, it asks the user. This does not cover a hook that never starts or times out.

## When the hook cannot run, including on Windows

The command needs `/usr/bin/python3`. By the [Claude Code hooks documentation](https://code.claude.com/docs/en/hooks), read on 2026-11-30 (the failure sentences came from a summary of the page, not verbatim text), a hook that cannot start, exits with a code other than 0 or 2, or times out is a **non-blocking error: the tool call goes ahead**. So where that path does not exist, **nothing is enforced**; the written rule in `AGENTS.md` is all that applies. On Windows, Claude Code runs command hooks in Git Bash if it is installed, otherwise in PowerShell, and a standard Windows Python installation does not provide `/usr/bin/python3`. This was not tested on Windows. The documentation describes an `onFailure: "block"` setting that would block instead; it is not set here, because it would stop every matched tool call on a machine without that interpreter.

## Update 2026-11-30: relaxed by the owner

This replaces "What it does" above where they differ. The rule is in the `file-scope` section of [`AGENTS.md`](../AGENTS.md).

| Call | Hook result |
|:--|:--|
| Only paths inside the repository | nothing |
| One file outside, read by `Read`, `Grep` or a shell command | nothing (before: asked) |
| Two or more outside paths, a folder, a glob, or `Glob` outside | **deny**, with the steps to take (before: asked) |
| The same, when every outside path is in `.claude/file-scope-approvals.local` | nothing |
| `Edit`, `MultiEdit`, `NotebookEdit` on any outside path | asks (unchanged) |
| The script raises an error | asks (unchanged) |

- The hook now **does deny**, unlike the sentence above. It never returns "allow", so "nothing" leaves the normal permission checks in place.
- **The approval is self-attested.** The agent writes the file after the advisor agrees; the hook cannot see the advisor's answer or check who wrote a line.
- **Weaker than before:** a single outside file, whatever it holds, no longer prompts through this hook, and a shell command that names one outside path passes even if it changes that file. Calls that each name one file are not added up.
- Tested on macOS on 2026-11-30 by sending hook input to the script: 17 of 17 cases as in the table, including a folder link that leaves the repository, a partly approved pair and malformed input. Not tested inside a Claude Code session started in this repository.
- **A session started in a parent folder uses the hook registered there.** On the development Mac the parent folder registers its own copy of the script, which this change does not touch.

