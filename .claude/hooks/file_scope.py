#!/usr/bin/env python3
"""Claude Code hook: ask the owner before a read leaves the Git repository.

Active only when the repository of the current working directory has the
`file-scope` tag in its AGENTS.md. Approving the prompt is the authorization.

PreToolUse: the hook prints nothing (the normal permission checks still apply;
it never answers "allow") when the Read tool opens the only outside file of the
task: one regular file that does not look like it holds credentials. It asks for
everything else outside the repository: a second distinct file, a folder, Grep,
Glob, any write tool and any shell command, which it cannot tell apart from a
write. Every outside path it sees is counted, also when it asks. It does not
know about advisor authorizations.

Since 2026-11-30 (owner) .claude/settings.json no longer matches Bash, so shell
commands do not reach this hook; the shell code below applies only if it is
matched again.

UserPromptSubmit: a new prompt starts a new count, except text that is marked as
a message from another session or a notification. It never prints anything.

File tools are checked exactly. Shell commands are checked on a best-effort
basis: only paths written in the command are seen, not paths built at run time
by variables, substitutions or programs.
"""
import fnmatch
import json
import os
import shlex
import sys
import tempfile

TAG = "tag: `file-scope`"
# Toolchain and device files that shell commands name. They are not user files.
# This list applies to shell commands only, never to the file tools.
SYSTEM = ("/bin", "/sbin", "/usr", "/System", "/dev", "/opt/homebrew",
          "/Library/Developer", "/Applications/Xcode.app")
FILE_TOOLS = ("Read", "Edit", "MultiEdit", "NotebookEdit", "Grep", "Glob")
# Outside files that may hold credentials: they are never free. Matched without case against each part of the
# path. The list cannot be complete; the written rule covers what it misses.
SECRET_PARTS = (".ssh", ".aws", ".azure", ".gnupg", ".kube", ".docker", ".claude-mem", "gcloud", "gh", "keychains",
                ".netrc", ".npmrc", ".pypirc", ".git-credentials", ".claude.json", ".env", ".env.*", "*.env",
                "*.pem", "*.key", "*.p8", "*.p12", "*.pfx", "*.jks", "*.keystore", "*.mobileprovision",
                "id_rsa*", "id_ed25519*", "id_ecdsa*", "id_dsa*", "github_rsa*", "*credential*", "*secret*",
                "*token*", "*password*", "*passwd*", "*cookie*", "*apikey*", "*api_key*",
                "settings.json", "settings.local.json", "gradle.properties", "local.properties",
                ".zshrc", ".zshenv", ".zprofile", ".bashrc", ".bash_profile", ".profile", "*_history")
# A prompt that starts like this was not typed by the owner, so it does not start a new count.
NOT_THE_OWNER = ("<cross-session-message", "another claude session sent a message", "<task-notification",
                 "<system-reminder", "[cross-session delivery notice")


def git_root(path):
    d = os.path.realpath(path)
    while True:
        if os.path.exists(os.path.join(d, ".git")):
            return d
        parent = os.path.dirname(d)
        if parent == d:
            return None
        d = parent


def active(root):
    try:
        with open(os.path.join(root, "AGENTS.md"), encoding="utf-8", errors="replace") as fh:
            return TAG in fh.read()
    except FileNotFoundError:
        return False


def under(path, base):
    return path == base or path.startswith(base.rstrip(os.sep) + os.sep)


def absolute(text, cwd):
    """Path text -> real path. A glob is cut back to its fixed parent folder."""
    for name in ("${HOME}", "$HOME"):
        if text.startswith(name):
            text = "~" + text[len(name):]
    cut = min([i for i in (text.find(c) for c in "*?[{") if i >= 0], default=-1)
    if cut >= 0:
        text = text[:cut].rpartition("/")[0] or ("/" if text.startswith("/") else ".")
    return os.path.realpath(os.path.join(cwd, os.path.expanduser(text)))


def file_tool_targets(tool, ti, cwd):
    if tool in ("Grep", "Glob"):
        base = absolute(ti.get("path") or ".", cwd)
        out = [base]
        pattern = ti.get("pattern" if tool == "Glob" else "glob") or ""
        if pattern.startswith(("/", "~")) or ".." in pattern.split("/"):
            out.append(absolute(pattern, base))
        return out
    path = ti.get("file_path") or ti.get("notebook_path")
    return [os.path.realpath(os.path.join(cwd, os.path.expanduser(path)))] if path else []


def shell_targets(command, cwd):
    lex = shlex.shlex(command, posix=True, punctuation_chars=True)
    lex.whitespace_split = True
    out, previous = [], ""
    for token in lex:
        parts = [token] + ([token.split("=", 1)[1]] if "=" in token else [])
        for part in parts:
            if not part or len(part) > 1000 or "\n" in part:
                continue
            path = absolute(part, cwd)
            named = part.startswith(("/", "~", "$HOME", "${HOME}")) or ".." in part.split("/")
            # a relative name counts only if it exists, which also catches links that leave the repository
            if (named or os.path.lexists(os.path.join(cwd, part))) and os.path.exists(path):
                if not any(under(path, s) for s in SYSTEM):
                    out.append(path)
            if previous == "cd" and os.path.isdir(path):
                cwd = path
        previous = token
    return out


def may_hold_credentials(path):
    return any(fnmatch.fnmatchcase(part, pattern)
               for part in path.lower().split(os.sep) for pattern in SECRET_PARTS)


def update_count(session, change):
    """Run change(state) on this session's state under a lock, so that parallel calls see each other."""
    import fcntl
    name = "".join(c for c in session if c.isalnum() or c in "-_")
    if not name:
        raise ValueError("no session id")
    folder = os.path.join(tempfile.gettempdir(), "claude-file-scope-count")
    os.makedirs(folder, mode=0o700, exist_ok=True)
    with open(os.path.join(folder, name + ".json"), "a+", encoding="utf-8") as fh:
        fcntl.flock(fh, fcntl.LOCK_EX)
        fh.seek(0)
        text = fh.read()
        state = json.loads(text) if text else {"files": [], "spent": False}
        result = change(state)
        fh.seek(0)
        fh.truncate()
        json.dump(state, fh)
        return result


def count_and_check(session, paths, many):
    """Count the outside paths of one call. True while the task has touched at most one outside file."""
    def change(state):
        state["files"] = sorted(set(state["files"]) | set(paths))
        state["spent"] = bool(state["spent"] or many)
        return not state["spent"] and len(state["files"]) <= 1
    return update_count(session, change)


def new_task(data):
    if (data.get("prompt") or "").lstrip().lower().startswith(NOT_THE_OWNER):
        return
    update_count(data.get("session_id") or "", lambda state: state.update(files=[], spent=False))


def ask(reason):
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "ask",
                                             "permissionDecisionReason": reason}}))


def main(data):
    tool, ti = data.get("tool_name", ""), data.get("tool_input") or {}
    if tool != "Bash" and tool not in FILE_TOOLS:
        return
    cwd = data.get("cwd") or os.getcwd()
    root = git_root(cwd)
    if not root or not active(root):
        return
    if tool == "Bash":
        targets = shell_targets(ti.get("command") or "", cwd)
    else:
        targets = file_tool_targets(tool, ti, cwd)
    outside = sorted({t for t in targets if not under(t, root)})
    if not outside:
        return
    # a listing or search counts as two or more files
    many = tool in ("Grep", "Glob") or any(os.path.isdir(t) for t in outside)
    within_one = count_and_check(data.get("session_id") or "", outside, many)
    if tool == "Read" and within_one and len(outside) == 1 and os.path.isfile(outside[0]):
        named = os.path.join(cwd, os.path.expanduser(ti.get("file_path") or ""))
        if not may_hold_credentials(outside[0]) and not may_hold_credentials(os.path.normpath(named)):
            return
    ask("file-scope: outside the repository %s: %s. Approve only if you authorize this read."
        % (os.path.basename(root), ", ".join(outside[:5])))


def run():
    data = None
    try:
        data = json.load(sys.stdin)
        if data.get("hook_event_name") == "UserPromptSubmit":
            new_task(data)
        else:
            main(data)
    except Exception as error:
        # A prompt hook's output would be added to the conversation, so it stays silent; the old count carries
        # over, which is stricter. A tool call fails closed: let the owner decide.
        if not (isinstance(data, dict) and data.get("hook_event_name") == "UserPromptSubmit"):
            ask("file-scope: the check failed (%s). Approve only if the command stays in the repository."
                % type(error).__name__)


if __name__ == "__main__":
    run()
