# The ask-owner hook

**Added 2026-11-30** at the owner's request. It supports the `ask-owner` rule of [`AGENTS.md`](../AGENTS.md).

## What it does

`.claude/settings.json` registers [`.claude/hooks/owner_question.py`](../.claude/hooks/owner_question.py) as a Claude Code `Stop` hook with a 5 second timeout. When the final reply of a turn looks like a request for the owner's decision, it returns `{"decision": "block", "reason": …}` with a fixed reason. The model then continues: it gathers the owner's earlier instructions, consults the advisor, and asks only if the advisor cannot decide. On that second stop Claude Code sets `stop_hook_active`, and the hook lets the turn end, so it blocks at most once in a row.

It is active when the repository of the current working directory has the `ask-owner` tag in its `AGENTS.md`, or its shared `.git` folder holds a file named `ASK_OWNER_REVIEW` (a local switch that is not committed).

## Limits

- A hook cannot call the advisor. It can only send the model back with an instruction; whether the model follows it is not checked.
- Detection is a guess from the wording: question marks and request phrases in Chinese and English, outside code blocks, quoted lines and links. A rhetorical question costs one extra round; a request worded another way is missed.
- Questions asked with the `AskUserQuestion` tool and permission prompts are not covered.
- It reads only `last_assistant_message`, never the transcript. Without that field it does nothing.
- It fails open: on an error, a timeout or a missing `/usr/bin/python3`, the turn ends normally.
- It was tested by running the script with made-up input. The input and output fields follow the [Claude Code hooks documentation](https://code.claude.com/docs/en/hooks), read on 2026-11-30.
