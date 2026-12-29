# Move the learn-codebase notes under docs/instructions/learn-codebase

State: DONE (2026-12-30)

## Prompt (verbatim task text, a coordinator's brief)

> Task: create a PR against master that moves the learn-codebase notes from docs/learn-codebase to docs/instructions/learn-codebase, matching CYLCURLNetworking (its watch root is docs/instructions/learn-codebase with notes/ inside). Owner asked in room (028c7e34): create PR to fix this path change.
>
> Steps:
> 1. Read the cyl-git skill in full before any git operation (HTTP/1.1). Read the cyl-ci-wait skill before waiting on CI.
> 2. Branch from current origin/master in a new worktree. Branch name: docs/learn-codebase-under-instructions.
> 3. git mv docs/learn-codebase/README.md and docs/learn-codebase/notes into docs/instructions/learn-codebase/ so that docs/instructions/learn-codebase/README.md and docs/instructions/learn-codebase/notes/ exist. Remove the now-empty docs/learn-codebase folder.
> 4. Find every reference to docs/learn-codebase (rg -n docs/learn-codebase across the repo: docs/instructions, .agents/skills, .claude, .claude-plugin, scripts, Tests, AGENTS.md, README). Change path references to docs/instructions/learn-codebase, keeping meaning. Do not change note contents beyond path references. Keep AGENTS.md and every instruction file under the 200-line cap.
> 5. Do not edit ~/.claude-mem/settings.json or any claude-mem setting, and do not touch other repos. The Mac and Windows watch roots stay as they are until this PR merges; the coordinator re-points them later.
> 6. Run local CI on the pushed head: bash Tests/run-local-ci.sh <sha>. Post the result as one PR comment starting with CI for <sha>. Do not cancel or re-run any job.
> 7. Open the PR as a draft. Title: docs: 📝 move learn-codebase notes under docs/instructions/learn-codebase. Base master. Body lists the moved files and the reference files changed. Post two PR comments: gitar auto-apply:on and gitar display:verbose.
> 8. Do not merge. Report the PR link, head SHA, local CI result, and the list of changed reference files. Then worker_done.

## Result

`docs/learn-codebase/README.md` and `notes/` moved with `git mv` to `docs/instructions/learn-codebase/`; no note content changed. Path references repointed, including the folder in the watch-root script of the guide and the version-check exemption in `Tests/check-install-versions.sh`. History (task logs, verbatim prompts, the notes themselves) keeps the old path. After the merge, the preflight prints `MISSING` until each computer's watch root points at the new folder. CI results: see the pull request comment.
