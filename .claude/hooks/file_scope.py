#!/usr/bin/env python3
"""PreToolUse hook for the `file-scope` rule: reading outside the Git repository.

Active only when the repository of the current working directory has the
`file-scope` tag in its AGENTS.md. For each call:

- A read of one file outside the repository needs no authorization.
- Two or more outside paths, or a folder (which holds many files), need an
  approval: each path must be listed in APPROVALS, which the agent writes after
  the advisor agrees. Otherwise the call is denied with the steps to take.
- The file tools that change files still ask the owner for any outside path.

The hook never returns "allow": when it has nothing to say it prints nothing, so
the normal permission checks still apply. It only checks that an approval was
written down, not who gave it. File tools are checked exactly. Shell commands
are checked on a best-effort basis: only paths written in the command are seen,
not paths built at run time by variables, substitutions or programs.
"""
import json
import os
import shlex
import sys

TAG = "tag: `file-scope`"
# Toolchain and device files that shell commands name. They are not user files.
# This list applies to shell commands only, never to the file tools.
SYSTEM = ("/bin", "/sbin", "/usr", "/System", "/dev", "/opt/homebrew",
          "/Library/Developer", "/Applications/Xcode.app")
FILE_TOOLS = ("Read", "Edit", "MultiEdit", "NotebookEdit", "Grep", "Glob")
WRITE_TOOLS = ("Edit", "MultiEdit", "NotebookEdit")
# One absolute path per line; lines starting with "#" are comments. Not committed: it holds local paths.
APPROVALS = os.path.join(".claude", "file-scope-approvals.local")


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


def decide(decision, reason):
    """Only "ask" or "deny": this hook never grants a permission."""
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": decision,
                                             "permissionDecisionReason": reason}}))


def approved(root):
    try:
        with open(os.path.join(root, APPROVALS), encoding="utf-8") as fh:
            lines = [line.strip() for line in fh]
    except FileNotFoundError:
        return set()
    return {os.path.realpath(os.path.expanduser(line)) for line in lines
            if line.startswith(("/", "~"))}


def main():
    data = json.load(sys.stdin)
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
    named = ", ".join(outside[:5])
    if tool in WRITE_TOOLS:
        decide("ask", "file-scope: change outside the repository %s: %s. Approve only if you authorize it."
               % (os.path.basename(root), named))
        return
    # One file needs no authorization. A folder, or a Glob search, reads many files.
    many = len(outside) > 1 or tool == "Glob" or any(os.path.isdir(t) for t in outside)
    if not many:
        return
    missing = [t for t in outside if t not in approved(root)]
    if missing:
        decide("deny", "file-scope: two or more files outside the repository %s need an approval: %s. "
               "First ask the advisor whether the access is necessary. If it agrees, add these paths to %s "
               "(one per line, with a comment giving the task and reason) and run the call again. If it says "
               "no, do not read them. If it cannot decide, or you have no advisor, ask the owner, naming the "
               "paths and the reason." % (os.path.basename(root), ", ".join(missing[:5]), APPROVALS))


if __name__ == "__main__":
    try:
        main()
    except Exception as error:  # fail closed: let the owner decide
        decide("ask", "file-scope: the check failed (%s). Approve only if the command stays in the repository." % type(error).__name__)
