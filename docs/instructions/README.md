# Instruction files

`CLAUDE.md` imports `AGENTS.md`, which holds the tagged agent rules; `instructions.md` holds the repository rules. A platform label is given only where the content matches it.

| File | Category | Platform label |
| :-- | :-- | :-- |
| [`CLAUDE.md`](../../CLAUDE.md) | Agent entry file (imports `AGENTS.md`) | |
| [`AGENTS.md`](../../AGENTS.md) | Agent rules, by tag | |
| [`instructions.md`](../../instructions.md) | Repository rules | |
| [`ci-cd.md`](ci-cd.md) | CI and CD rules | CI/CD, release |
| [`ci-wait.md`](ci-wait.md) | Checklist while waiting for CI (skill `cyl-ci-wait`) | CI/CD |
| [`git.md`](git.md) | Git operations (skill `cyl-git`) | |
| [`memory.md`](memory.md) | claude-mem rules | |
| [`memory-checklist.md`](memory-checklist.md) | claude-mem checklist (skill `cyl-memory`) | |
| [`learn-codebase.md`](learn-codebase.md) | learn-codebase guide, sections 0 to 2 (read with the next two) | |
| [`learn-codebase-run.md`](learn-codebase-run.md) | learn-codebase guide, sections 3 to 5 | |
| [`learn-codebase-publish.md`](learn-codebase-publish.md) | learn-codebase guide, sections 6 to 9 | |
| [`naming.md`](naming.md) | Naming of new code (skill `cyl-naming`) | |
| [`example-demo.md`](example-demo.md) | Example apps (skill `cyl-example-demo`) | iOS, Mini Program |
| [`resources.md`](resources.md) | Images and icons on every platform (skill `cyl-resources`) | |
| [`simulator-run.md`](simulator-run.md) | Simulator runs (skill `cyl-simulator-run`) | iOS |
| [`cyl-dealloc-block-executor-integration`](../../.agents/skills/cyl-dealloc-block-executor-integration/SKILL.md) | Integrator skill, kept in place: `.claude-plugin/plugin.json`, the Swift mirror, the README `curl` command and `Tests/test-release-bump.sh` use this path | |
