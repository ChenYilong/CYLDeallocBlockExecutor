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
