> **Not reviewed.** AI-generated notes on commit 9dc7539, read 2026-12-16; unverified unless marked reproduced.

# Repository rules (AGENTS.md, instructions.md, docs/instructions/, skills, plugin)

Labels: **read only** unless marked reproduced.

## Where the rules live (instructions.md:7-21)
instructions.md (repository rules) -> AGENTS.md (tagged rules) -> docs/instructions/ci-cd.md and memory.md (full rules) -> .agents/skills/* (checklists). When a skill and instructions.md disagree, instructions.md wins (:65). instructions.md says it inherits the vault's root instructions.md; that parent file is outside the checkout and was not read.

## Working rules (instructions.md:23-29)
- English for instructions, skills, docs, comments, commits. Commitizen commits with the author body line given in instructions.md. Never commit `._*` files.
- Log every task in docs/ (TODO then DONE) with the prompt verbatim; docs/Lifecycle-Callbacks.md is the main log.
- Screenshots and other attachments go to the separate image repository (AGENTS tag `assets`); never an image under docs/. CI enforces it (`Tests/check-no-docs-images.sh`, run in `changes` and in `shellcheck`).
- Tests: lifecycle script (debug and release), `sh scripts/release.sh spm HEAD`, CI.

## AGENTS.md tags (AGENTS.md)
| Tag | Rule in one line |
|---|---|
| memory | read docs/instructions/learn-codebase/README.md before learn-codebase; repository is public, no local paths, user names, e-mail or credentials in notes |
| reply-greeting | every reply starts "Hi, <OS>/<project>:" |
| file-scope | read only inside the repository; one outside file per task is free, two or more need the advisor; hook `.claude/hooks/file_scope.py`; shell commands are authorized by default |
| ask-owner | before ending a turn with a question, consult the advisor; merges, force pushes, deletions, tags, releases, permission changes, credentials stay with the owner |
| ci-cd | local build first, then a related session (iOS to `mac*`, others to `win*`), GitHub last; query CI through the GitHub MCP, not curl; documents-only skip; stale-run check after every push |
| git | read the cyl-git skill in full first; HTTP/1.1 for fetch, clone, pull, push |
| resources | iOS images are the source; copy to every port in the same task; no bundle in the core library |
| example | SwiftPM only for the iOS Example; Liquid Glass first with a flat switch; light and dark gradient backgrounds with waves; Mini Program AppID is read from one designated file and never printed or committed |
| assets | image repository folder `CYLDeallocBlockExecutor/docs/assets`; local clone is a sibling folder; embed via raw.githubusercontent URL |

## CI and release rules (docs/instructions/ci-cd.md, 108 lines)
- Report local CI before GitHub CI in an Item / State table (:7-18).
- Start `bash Tests/run-local-ci.sh <sha>` with every push, fix until every job is `exit=0`, post the result as one comment per head on the pull request; when GitHub fails but local passed, find why and change ci.yml and run-local-ci.sh in the same commit (:20-28).
- With a `workflow`-scoped gh login, create the environment `release` (owner as required reviewer) and put workflow files on master (:30-38).
- pub.dev: first version by hand, owner enables automated publishing, variable PUB_DEV_ENABLED=true; a workflow_dispatch re-run cannot publish there (:40-48).
- Documents-only skip, 10 numbered rules (:81-96). Stale runs: never cancel the head's run, a release run, a documents-only run (:100-107).

## Memory rules (docs/instructions/memory.md, scripts/check-claude-mem.py)
Read AGENTS memory section, memory.md and the learn-codebase README before any memory operation. Default check: `python3 -I scripts/check-claude-mem.py` (read-only; PASS/WARN/FAIL; worker health, sync status, device name ASCII, device ID set, host name, Bun). Fix record 2026-12-09: a non-ASCII device name made sync fail for about 47 hours; only the device name is changed, never the device ID; code fix stays local. The script was not run here.

## Skills in .agents/skills (8) and the plugin [read only; manifests validated]
| Skill | Kind | Exposed by plugin |
|---|---|---|
| cyl-dealloc-block-executor-integration | integrator | yes |
| cyl-naming, cyl-example-demo, cyl-resources, cyl-ci-wait, cyl-git, cyl-simulator-run, cyl-memory | maintainer | no |
- .claude-plugin/plugin.json: plugin cyldeallocblockexecutor-skills 1.5.3 (since 2026-12-17 `release.sh bump` sets it to the release version; it was 0.1.0 until 2026-12-19), `skills` array with the one integration path. marketplace.json: marketplace cyldeallocblockexecutor, one plugin with source "./". `claude plugin validate .` passed with one advice line (no marketplace install line in the root README.md) [reproduced].
- The mirror copies all eight skills but the plugin lists one; the front page template (scripts/swift-mirror-README.md) tells integrators to add the marketplace with `ChenYilong/CYLDeallocBlockExecutor-Swift#<tag>` and install `cyldeallocblockexecutor-skills@cyldeallocblockexecutor`.

## Naming (instructions.md:31-61, skill cyl-naming)
Unchanged: types keep CYL; members of our own types no prefix; members added to system types cylFoo with @objc(cyl_foo) when Objective-C must see it; globals cylFoo; 1.3.0 names stay as deprecated shims; ObjC selectors unchanged; Android resources cyl_; Dart, JS and ArkTS global names keep a prefix. Added 2026-11-30: a member with no Objective-C form gets a separate `@objc(...)` member hidden from Swift with `@available(swift, obsoleted: 1.0)`; `Tests/LifecycleTests/CYLObjCCompatTests.m` must call every 1.3.0 selector.

## Inconsistencies seen
- instructions.md:132 says a mirror holds "Package.swift, the sources, LICENSE and README only"; sync-swift-mirror.sh:41-47 and the mirror README template also ship `.agents/skills` and `.claude-plugin` [reproduced by reading both].
- instructions.md:125 lists SwiftPM versions of sister packages (tab bar from 1.100.6, menu from 1.0.1); not rechecked against the Example project.
