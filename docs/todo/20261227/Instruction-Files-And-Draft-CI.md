# Instruction files into docs/instructions/, no CI for draft pull requests

State: TODO

## Prompt (verbatim task text, local checkout path shortened)

> 1. Locate the instruction files of this project: root CLAUDE.md and AGENTS.md (the agent Claude files), docs/instructions/, the skills (.agents/skills/ and any .claude/skills/), and docs/learn-codebase/ if it exists. Confirm the category of each file. Give a platform label (iOS, Android, Flutter, React Native, HarmonyOS, Mini Program, macOS, Windows, CI/CD, release, lint) only when the content matches it; otherwise leave the label out.
>
> 2. Measure every agent Claude file with wc -l. Any file over 200 lines: move its detail into docs/instructions/ and leave a short pointer in the root file so the root file stays under 200 lines. Move the matching skill files and learn-codebase files into docs/instructions/ as the owner asked. If docs/learn-codebase/README.md does not exist, create it, written entirely in English. Keep all content; delete nothing. Preserve existing comments and links, and fix any relative links the move breaks.
>
> 3. Change .github/workflows/ci.yml so the CI does not run for pull requests in draft status or not ready for review (for example job-level if: github.event.pull_request.draft == false, on every job that runs for pull requests). Keep the changes job and Tests/ci-changes.sh working. Keep Tests/run-local-ci.sh and Tests/test-ci-changes.sh consistent with ci.yml if they must change. Report that open drafts PR 105 and PR 106 now get no CI until marked ready; do not change those PRs.

## Result

See the pull request.
