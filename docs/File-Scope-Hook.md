# The file-scope hook in `.claude/settings.json`

**Decision (owner, 2026-11-30): keep it** in the public repository and document it here.

## What it does

`.claude/settings.json` registers [`.claude/hooks/file_scope.py`](../.claude/hooks/file_scope.py) as a Claude Code hook for two events. It runs `/usr/bin/python3 -I` with a 10 second timeout. It applies the `file-scope` rule of [`AGENTS.md`](../AGENTS.md) and is active only while that file has the tag. It only affects people who use Claude Code in this repository; it is not part of the library.

- **`PreToolUse`** (`Read`, `Edit`, `MultiEdit`, `NotebookEdit`, `Grep`, `Glob`): when a call names a path outside the Git repository of the current working directory, it asks the user to approve the call, with one exception below. It does not deny anything, and it never answers "allow".
- **The exception (2026-11-30):** it prints nothing, so the normal permission checks decide, when the `Read` tool opens the only outside file of the task: one existing regular file, and neither the path as written nor its real path looks like it holds credentials. Reading that file again stays silent. A second distinct file, a folder, `Grep`, `Glob`, or a write tool asks. Outside paths are counted also when the hook asks, even if the user then refuses.
- **`UserPromptSubmit`:** a new prompt starts a new count. Text that starts like a message from another session or a notification does not. It prints nothing. The count is kept per session in a `claude-file-scope-count` folder in the system temporary folder, under a file lock. If the count cannot be read or written, the hook asks.

## Limits

- **Shell commands are not checked (owner, 2026-11-30).** `Bash` was removed from the matcher, so the owner is not asked about them by this hook. This includes reading, writing and deleting outside the repository; only the other permission checks, the sandbox and the written rule cover those. The script still has its shell parser, which this registration does not use; the limit below about shell paths applies only if `Bash` is matched again.
- It is not a security boundary.
- It does not know about advisor authorizations, so it asks from the second file even when the advisor has agreed.
- The credential check looks only at names. It cannot recognize a secret or private data in a file with an ordinary name.
- It recognizes messages that are not from the owner by how they start. The text Claude Code gives the hook for such messages was not checked in a live session; one that starts differently would start a new count.
- A prompt the owner sends while a task is running may start a new count, if Claude Code runs `UserPromptSubmit` for it.
- The new behaviour was tested by running the script with made-up input, not in a live Claude Code session.
- For shell commands it sees only paths written in the command, not paths built at run time. Paths under system and toolchain folders are skipped for shell commands.
- Other tools, such as MCP servers and web tools, are not checked.
- If the script raises an error while checking, it asks the user. This does not cover a hook that never starts or times out.

## When the hook cannot run, including on Windows

The command needs `/usr/bin/python3`. By the [Claude Code hooks documentation](https://code.claude.com/docs/en/hooks), read on 2026-11-30 (the failure sentences came from a summary of the page, not verbatim text), a hook that cannot start, exits with a code other than 0 or 2, or times out is a **non-blocking error: the tool call goes ahead**. So where that path does not exist, **nothing is enforced**; the written rule in `AGENTS.md` is all that applies. On Windows, Claude Code runs command hooks in Git Bash if it is installed, otherwise in PowerShell, and a standard Windows Python installation does not provide `/usr/bin/python3`. This was not tested on Windows. The documentation describes an `onFailure: "block"` setting that would block instead; it is not set here, because it would stop every matched tool call on a machine without that interpreter.
