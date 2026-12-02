---
name: cyl-git
description: How to run git in this repository (the `git` tag of AGENTS.md). Read this file in full before any git operation: clone, fetch, pull, push, ls-remote, submodule update, or a script that runs one of them. Git talks to GitHub over HTTP/1.1, not HTTP/2.
---

# Git operations

The rule is the `git` tag of `AGENTS.md`. When they disagree, `AGENTS.md` wins; fix this file.

## Before any git operation

1. Read this file in full. Reading only the first lines does not count.
2. Then run the git command with the options below.

## HTTP/1.1 first (owner, 2026-12-02)

Git pulls over HTTP/1.1. HTTP/1.1 has priority over HTTP/2 for every command that talks to GitHub.

Why: a large repository such as CYLTabBarController is downloaded over one HTTP/2 connection; GitHub or a proxy cancels the HTTP/2 stream in the middle of the pack and git fails with `RPC failed; curl 92 HTTP/2 stream 5 was not closed cleanly: CANCEL (err 8)` or `early EOF` / `invalid index-pack output`. HTTP/1.1 uses one connection per request and does not hit this.

How:

- One command: `git -c http.version=HTTP/1.1 fetch origin` (the same for `clone`, `pull`, `push`, `ls-remote`).
- With the GitHub credential helper (when the push needs it): `git -c http.version=HTTP/1.1 -c credential.helper= -c credential.helper='!gh auth git-credential' push origin <branch>`.
- A whole repository: `git config http.version HTTP/1.1` (stored in that repository's `.git/config`). `git config --global http.version HTTP/1.1` is the owner's choice for the whole machine.
- Do not switch back to HTTP/2 to "retry". If HTTP/1.1 also fails, read the error (a `429`, a lock file, a missing ref) and fix that; a failure with `HTTP/2` in the message is the signal that the option was missing.
- Scripts that run git (for example `Tests/run-local-ci.sh`, `scripts/release.sh`) use `git -c http.version=HTTP/1.1` too; add it when you write or change one.
- `pod install`, `swift package resolve` and `xcodebuild -resolvePackageDependencies` run git themselves. When one of them fails with an HTTP/2 error, set the repository option above (or `GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.version GIT_CONFIG_VALUE_0=HTTP/1.1` in the environment) and run it again.

## Related rules

- The `ci-cd` tag of `AGENTS.md`: CI results, and why a local clone before a push is not a replacement for the run on GitHub.
- The vault rules: a worktree shares `git stash`; never `git add` a deleted path; exact paths only.
