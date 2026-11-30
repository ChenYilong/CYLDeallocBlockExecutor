#!/usr/bin/env python3
"""Stop hook: before a turn ends on a question for the owner, send the model back once.

A hook cannot call the advisor. It refuses to end the turn one time, with a fixed
reason that tells the model to apply the `ask-owner` rule of AGENTS.md. When the
turn is already continuing because of a Stop hook, it lets it end.

Active when the repository of the current working directory has the `ask-owner`
tag in its AGENTS.md, or its shared .git folder holds a file named
ASK_OWNER_REVIEW. It reads only the final reply, which Claude Code passes in, and
never the transcript. Question detection is a guess from the wording.

Unlike file_scope.py, it fails open: on any error the turn ends normally, because
a broken Stop hook must not trap a session.
"""
import json
import os
import re
import sys

TAG = "tag: `ask-owner`"
MARKER = "ASK_OWNER_REVIEW"
ASKS = (
    r"[?？](?=\s|$|[)）】」”\"'*_|])",
    r"请(你|您)?(先|直接)?(回复|回答|选择|选|确认|决定|授权|批准)",
    r"回复\s*[`“「\"]",
    r"需要(你|您)(来)?(确认|决定|授权|批准|同意|选择)",
    r"(?i)\bplease (confirm|reply|choose|decide|approve|authori[sz]e)\b",
    r"(?i)\b(should i|do you want|would you like|let me know (if|whether|which))\b",
)
REASON = ("ask-owner: your final reply seems to ask the owner to decide or confirm something. Before ending the turn, "
          "apply the `ask-owner` section of AGENTS.md: bring the owner's earlier instructions and decisions on this "
          "question into the conversation (task documents, memory and Context, under the file-scope rule), then "
          "consult the advisor. If it can decide, act on that and tell the owner the decision and what it rests on. "
          "Ask only what the advisor cannot decide or only the owner may decide. If you already did this for this "
          "question, or nothing needs a decision, end the turn.")


def first_line(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            return fh.readline().strip()
    except OSError:
        return ""


def git_root(path):
    d = os.path.realpath(path)
    while True:
        if os.path.exists(os.path.join(d, ".git")):
            return d
        parent = os.path.dirname(d)
        if parent == d:
            return None
        d = parent


def common_dir(root):
    """The shared .git folder, also for a linked worktree."""
    own = os.path.join(root, ".git")
    line = first_line(own) if os.path.isfile(own) else ""
    if line.startswith("gitdir:"):
        own = os.path.join(root, line[7:].strip())
    link = first_line(os.path.join(own, "commondir"))
    return os.path.realpath(os.path.join(own, link)) if link else os.path.realpath(own)


def active(root):
    if os.path.isfile(os.path.join(common_dir(root), MARKER)):
        return True
    try:
        with open(os.path.join(root, "AGENTS.md"), encoding="utf-8", errors="replace") as fh:
            return TAG in fh.read()
    except OSError:
        return False


def asks_the_owner(reply):
    text = re.sub(r"(?ms)^\s*(```|~~~).*?^\s*\1\s*$", " ", reply)      # fenced code
    text = re.sub(r"(?m)^\s*>.*$", " ", text)                            # quoted lines
    text = re.sub(r"https?://[^\s)>\]]+", " ", text)                     # links
    text = re.sub(r"(不用|无需|不需要|不必)(你|您)?(回复|回答|确认|决定)", " ", text)
    if any(re.search(pattern, text) for pattern in ASKS[2:3]):            # "reply `a`" needs the backtick
        return True
    text = re.sub(r"`[^`\n]*`", " ", text)                              # inline code
    return any(re.search(pattern, text) for pattern in ASKS)


def main():
    data = json.load(sys.stdin)
    if data.get("hook_event_name") != "Stop" or data.get("stop_hook_active") is not False:
        return
    reply = data.get("last_assistant_message")
    if not isinstance(reply, str) or not asks_the_owner(reply):
        return
    root = git_root(data.get("cwd") or os.getcwd())
    if root and active(root):
        print(json.dumps({"decision": "block", "reason": REASON}))


if __name__ == "__main__":
    try:
        main()
    except Exception:  # fail open: never trap a session
        pass
