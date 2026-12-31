# Point skill and learn-codebase references at docs/instructions/

State: DONE (2026-12-29)

## Prompt (verbatim task text, a coordinator's brief)

> On master (which has PR 111 and PR 107 merged), find every plugin.json and every doc that names learn-codebase or the skill files under .agents/skills or docs/learn-codebase, and point them at the new locations under docs/instructions (learn-codebase.md, learn-codebase-run.md, learn-codebase-publish.md; skill bodies under docs/instructions/). Check each reference resolves to an existing file. Do not move any file, do not touch docs/learn-codebase/notes (generated) or docs/learn-codebase/README.md beyond its links, and do not change .github/workflows. Read the cyl-git skill in full before any git operation (HTTP/1.1). Run local CI (bash Tests/run-local-ci.sh <sha>) on the pushed head and post one PR comment with the table. Open one draft PR. Do not merge, do not mark ready, do not cancel any run. Report the PR link, the list of changed references, and any reference you could not resolve.

## Result

References repointed in `AGENTS.md` (2), `instructions.md` (1) and `scripts/sync-swift-mirror.sh` (1, comment). `.claude-plugin/plugin.json` was checked and is correct: the integrator skill stays in `.agents/skills/`. CI results: see the pull request comment.
