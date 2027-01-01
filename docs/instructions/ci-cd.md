# CI and CD rules (tag: `ci-cd`)

The short form is the `ci-cd` tag of `AGENTS.md`. This file holds the full rule. English only. When they disagree, this file wins; fix `AGENTS.md`.

**Read this file in full before every CI or CD operation (owner, 2026-12-07).** CI and CD operations include waiting for or reading CI, changing a workflow, pushing a commit that CI will test, re-running or cancelling a run, creating or changing an environment, secrets or variables, tagging, releasing and publishing. Read the whole file, then act; reading only the short form in `AGENTS.md` or the first lines does not count.

## Report local CI before GitHub CI (owner, 2026-12-07)

Every report about CI gives the local result first and the GitHub result second, in one table with the columns Item and State. Example from CYLTabBarController:

| Item | State |
| :-- | :-- |
| Local CI | 16 passed, 1 failed on the network (Example-Rive), Example-PAG running, spm-products and android not started |
| GitHub CI on 3f6ae278d | Still running; it is the gate for the merge |

- The local row counts passed, failed (with the cause, such as the network) and still running jobs, and names jobs not started.
- The GitHub row names the commit SHA and says what the run decides (for example the gate for the merge).
- No local run (for example a documents-only change): say so in the local row and why, never leave the row out.

## Local CI dry run with every CI operation, result on the pull request (owner, 2026-12-10)

Before any CI operation, read this file in full (see the top of this file), then:

1. **Start the local dry run with the push.** When you push a commit that CI will test, or start or re-run a GitHub run, start `bash Tests/run-local-ci.sh <sha>` on this machine at the same time, on the same commit (fresh clone on APFS, your own simulators). Run it with `bash`: the script has no execute bit.
2. **Make it all green before GitHub CI reports.** While GitHub CI is queued or running, read every local job with a non-zero exit, fix the cause, push, and run the dry run again on the new head. Repeat until every job prints `exit=0`. A job that fails only because of the network or this machine is run again; if it still cannot pass, the comment says which job and why.
   **Network fetches are retried (owner task, 2026-12-21).** On PR #91 the jobs `example`, `flutter-ios` and `flutter` failed once (exit 74 and 69: `Failed to connect to github.com port 443 after 75006 ms`, pub.dev socket error) and passed unchanged on a re-run: they are the jobs that fetch packages (SwiftPM clone, `pub get`) with no retry. `Tests/run-local-ci.sh` now runs `net_check <host>` (a short curl probe, up to 3 tries, 3 s apart; exit 75 and a message that says it is the network, not the code) and `retry 4` around `xcodebuild -resolvePackageDependencies` and `pub get` (exit 65, 126 and 127 are not retried: a build error or a missing tool), then builds. Run the dry run in a session whose sandbox allows github.com and pub.dev, or the probe fails fast.
3. **Post the result on the pull request.** Post the dry run as a comment on the pull request, one comment per tested head: the commit SHA, macOS and Xcode versions, one line per job (`<job> exit=<code> <time>`, as the script prints it), the total (for example "15 / 15 passed in 8.5 min"), and what was fixed between runs. A push without a pull request records the same result in the task log.
4. **Documents-only heads.** GitHub CI skips the build jobs for a documents-only head (section "Documents-only changes skip the CI jobs"); the local dry run still runs, so the comment shows the code of the head passes. That skip is expected and is not a difference between local and GitHub CI.
5. **When GitHub CI fails, find why the local CI did not.** Compare the failed GitHub job with its local job (table in `docs/instructions/ci-wait.md`): a job or step that is only in `ci.yml`, a different tool or runner version, an environment variable, a cache, the network. Write the cause in a pull request comment. When the two check different things, change `.github/workflows/ci.yml` and `Tests/run-local-ci.sh` in the same commit so that they run the same checks (a workflow file needs the `workflow`-scoped `gh` login; without it, leave a patch in `docs/todo/`). A failure that only the GitHub runner can show (runner not acquired, a hosted-service outage) needs no change; say so in the comment.

## Simulator tool: mobai (owner, 2026-12-18)

**Simulator tool: mobai (owner, 2026-12-18).** When you dry-run local CI (`Tests/run-local-ci.sh`), use mobai (the tap `mobai-app/tap`, tool `simslim`) first for the simulator: `simslim on <udid>` slims your own simulator (`Tests/run-local-ci.sh` does it in `new_sim`). It does not take screenshots or launch apps: install, launch, debugging and screenshots stay with `xcrun simctl`. If it is not installed on this machine, install it and use it: `brew install mobai-app/tap/simslim`. Homebrew refuses a formula from an untrusted tap (`brew trust mobai-app/tap` once; trusting a third-party tap is the owner's decision, so ask for it when brew says so). Your own simulators and the shutdown rules in `instructions.md` ("Simulator rules") still apply. Without mobai (not installed and not trusted), say so in the CI report and fall back to `xcrun simctl`.

Every CI or CD operation starts with reading this whole file (see the top). The same order holds for the `example` tag: read `docs/instructions/example-demo.md` in full before any example operation.

## Release setup on this machine (owner, 2026-12-07)

When the GitHub CLI login has the `workflow` scope (`gh auth status` lists `workflow`), do these steps on this machine with `gh`; do not leave them to the owner as a patch or a browser task:

1. **Environment.** Create the environment `release` (Settings > Environments, or `gh api -X PUT repos/<owner>/<repo>/environments/release`), with the owner as required reviewer (`docs/Publishing-Platforms.md`). If it exists, check its required reviewer and fix it.
2. **Workflow files on `master`.** Add the workflow file (for example `.github/workflows/publish-platforms.yml`) on `master`, and apply any workflow patch left in `docs/todo/` because a login lacked the `workflow` scope; remove the patch file in the same commit. Pushing to `master` is the owner's decision (`ask-owner`): do it when the owner asked for it, otherwise open a pull request.
3. Check the result: `gh api repos/<owner>/<repo>/environments/release`, and the workflow on `master` parses as YAML.

Without the `workflow` scope, keep the rule in `AGENTS.md`: leave the workflow change as a patch in `docs/todo/`.

## pub.dev: first version by hand, then automated publishing (owner, 2026-12-07)

pub.dev accepts automated publishing only for a package that already exists. Do it as CYLTabBarController does (`cd CrossPlatform/flutter_cyltabbar && dart pub publish` there), with this repository's package:

1. **The first version by hand.** The package is `cyl_dealloc_block_executor` in `Flutter/`. Run `bash scripts/publish-platforms.sh flutter <version>` (dry run; it prints a staged copy with the release version), then in that staged copy run `dart pub publish`. The owner confirms the upload in the browser (Google sign-in). Skip this step when the version is already on pub.dev (`https://pub.dev/api/packages/cyl_dealloc_block_executor`).
2. **Then turn on automated publishing** for this repository: pub.dev > the package > Admin > Automated publishing: GitHub Actions, repository `ChenYilong/CYLDeallocBlockExecutor`, tag pattern `{{version}}`, and leave "require environment" off (owner, 2026-12-07). This page needs the owner's pub.dev login; there is no API for it. Done by the owner on 2026-12-07.
3. **Then switch the job on (owner, 2026-12-07):** set the repository variable `PUB_DEV_ENABLED` to `true` (`gh variable set PUB_DEV_ENABLED --body true`) and confirm it with `gh variable list`. The job `pub-dev` of `publish-platforms.yml` has `if: vars.PUB_DEV_ENABLED == 'true'`; without the variable it is skipped. Set on 2026-12-07.
4. **From then on, every version tag publishes to pub.dev.** In this repository the workflow is `publish-platforms.yml` (a tag push), not `release.yml`. pub.dev accepts only a run started by the tag push: a `workflow_dispatch` re-run cannot publish to pub.dev, so a failed pub.dev upload is redone by hand (step 1) or with a new tag. The job still runs in the environment `release`, so the owner approves it like the other uploads.
5. Before steps 2 and 3, the job fails with "Only users are allowed to upload new packages" or a missing-configuration error; that failure is expected and is not fixed in code.

Owner, 2026-12-01. **When a task needs CI results, use these in order. GitHub CI is the last choice.**

1. **Build on this machine first.** Run the jobs of [`.github/workflows/ci.yml`](../../.github/workflows/ci.yml) step for step on the commit in question: a fresh clone on an APFS volume (not an exFAT one), clean derived data, and your own simulator by UDID (see "Simulator rules" in `instructions.md`). Record the macOS, Xcode and simulator runtime versions; CI runs on `macos-26`.
2. **Then ask a related session.** If a job cannot be built here (for example a missing tool or runtime), send that job and the exact commit SHA to a related session and check that the message arrived. **iOS jobs go to a session whose name begins with `mac`; jobs of every other platform go to a session whose name begins with `win`** (ignore upper and lower case). If no such session exists or answers with a result, the step has failed. A peer's result is evidence, never an approval.
3. **Wait for GitHub CI only when nothing above can run a job that replaces it.** A result GitHub already has for the same SHA counts and needs no waiting.

**While you wait (owner, 2026-12-02).** Every time you wait for CI results, do not idle: run the local equivalent of the CI jobs, then debug and fix every failure you find.

- Run `bash Tests/run-local-ci.sh <commit>`: it runs each job of `.github/workflows/ci.yml` on this machine, one line per job. The checklist is [`ci-wait.md`](ci-wait.md).
- When you add or change a job in `ci.yml`, add the same job to `Tests/run-local-ci.sh` in the same commit.
- A failure found locally is fixed and pushed without waiting for GitHub to report the same failure.
- **Watch for one hour and keep fixing (owner, 2026-12-02).** Every time you wait for CI, watch the GitHub run of the head commit for up to one hour (poll every 15 to 60 seconds in a background command). When a job fails, read its log (`gh run view <id> --log-failed`), fix the error, push, and watch the new run. Repeat until every job is green or the hour is over. If the hour ends first, report which jobs are still queued or running; do not stop watching only because a job is queued.
- **Pull with HTTP/1.1 (owner, 2026-12-02; tag `git`).** Every git fetch, clone or pull in your own commands uses `git -c http.version=HTTP/1.1` first, before HTTP/2: the download of the large CYLTabBarController repository (the `example` and `remote` jobs, `pod install`, `swift package resolve`) fails with `HTTP/2 stream … was not closed cleanly: CANCEL` otherwise. Read the `git` tag file before running git. Scripts that run git (`Tests/run-local-ci.sh`, `scripts/release.sh`) set HTTP/1.1.
- The `example` job takes its dependencies through SwiftPM (owner, 2026-12-04; tag `example`): use fresh derived data.
- Check that GitHub shows the checks of the head commit. A run of the same branch that is still queued holds the concurrency group, and a newer run waits "pending" with no checks. Cancel the runs of superseded commits (never a run of the head) so the head's run starts. Never add a skip marker to a commit message.

**Query CI through the GitHub MCP (owner, 2026-12-02).** Observed in CYLSearchViewController: a watcher that polled `api.github.com` with `curl` hit the unauthenticated limit (60 requests per hour per IP, shared by every session on the machine), got an error body, and one version read the empty answer as "all finished" and reported a false result. The GitHub MCP is authenticated and was not limited.

- To read the state of CI (workflow runs, jobs, job logs, check runs, pull request status, branch protection, rulesets, run cancel or re-run), use the GitHub MCP tools first: `actions_list`, `actions_get`, `get_job_logs`, `pull_request_read` (`get_status`, `get_check_runs`), `list_branches`, `actions_run_trigger`. Do not use `curl`, WebFetch or the unauthenticated REST API for this.
- `curl` against `api.github.com` is allowed only when the MCP cannot answer, and then with a token (`GH_TOKEN`) and never in a loop faster than one request per 60 seconds. An answer without the expected field (for example no `workflow_runs`), an HTTP 403 or 429, or an empty body means UNKNOWN. UNKNOWN is never "finished", never "green" and never "no failure": report it and retry through the MCP.
- A background watcher (Monitor with an until loop) must not decide from a bare `curl` answer. It may only (a) poll slowly with a token and treat any error as UNKNOWN, or (b) just notify when a time limit has passed, after which the agent asks the MCP. The final answer about a run always comes from an MCP call made in the agent's own turn.
- In CI workflow files, `gh api` with `GH_TOKEN: ${{ github.token }}` is fine (the job token has its own limit).
- When a result looks surprising (a job "finished" in a minute, a count of zero), check it once through the MCP before reporting.

Limits added by agents:

- A job that fails because of the code is a result. Fix the code; do not move it elsewhere until it passes. To tell whether the change caused it, run the same job on a clean `master`.
- **Documents-only changes skip the CI jobs (owner, 2026-12-02).** The full rule is the section "Documents-only changes skip the CI jobs" below.
- This rule only says where results come from. Merging, tags, releases and publishing stay with the owner (see `ask-owner`). Never merge with `--admin`.


## Draft pull requests run no CI (owner, 2026-12-27)

A pull request in draft (not ready for review) gets no CI run.

- `ci.yml` puts `if: github.event_name != 'pull_request' || github.event.pull_request.draft == false` on the job `changes`. Every other job `needs: changes`, so it is skipped too. **A new job must also need `changes`**, or it runs on drafts.
- `on.pull_request.types` lists `ready_for_review`, so marking the pull request ready starts the CI. Pushes to `master` and manual runs are unchanged; converting a pull request back to draft cancels nothing.
- Skipped checks are not green checks: on a draft, nothing was tested. Report them as "skipped (draft)". The local dry run (below) still runs on every pushed head.

## Stop the run after the first failed job (owner, 2026-12-28)

Every job of `ci.yml` ends with a step `if: failure()` that runs `gh run cancel` on its own run (permission `actions: write`). The run cannot succeed any more, so the other jobs stop early. It never touches another run or branch; this is the one cancel of a head run that the rules below allow.

- A new job gets the same last step, after any `if: always()` step, so that uploads finish first.
- The cancelled jobs have no result. After the fix (or for a flaky failure), use "Re-run failed jobs", which also re-runs the cancelled ones.
- Not covered: a job that hits `timeout-minutes` is cancelled, not failed, and a pull request from a fork has a read-only token.
- `release.yml` and `publish-platforms.yml` have no such step: a cancel there could leave a release half published.

## Merge-conflict gate (owner, 2026-12-28)

Before any CI step, a pull request is checked for merge conflicts with its base branch.

- The first step of the job `changes` after the checkout runs `bash Tests/check-merge-conflicts.sh origin/<base> <head SHA>` (pull requests only; a push to `master` has none). It runs `git merge-tree --write-tree` (git 2.38 or later), which changes no file or commit, and prints the conflicting paths.
- A conflict, or a check that cannot run, fails `changes`: every other job `needs` it, so none runs its steps, and the cancel step stops the run.
- GitHub's `mergeable` flag is not used: it can be `null` while GitHub computes it.
- GitHub starts no `pull_request` run while a pull request conflicts ([events that trigger workflows](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#pull_request)). Such a pull request shows no checks at all, which is not green. The step covers a base that moved after the event (a queued run, a re-run).
- `Tests/run-local-ci.sh` does the same first, against `master` of `origin` (another base: `CYL_BASE_REF`). A conflict stops it before the jobs; if it cannot check, it reports `merge-conflicts exit=127` and fails at the end.

## Documents-only changes skip the CI jobs (owner, 2026-12-02)

Copied and adapted from CollectionViewClassifyMenu (`docs/prompts/ci-documents-only.md` on its branch `feat/harmony`, its pull request #32).

Goal: a push or pull request that changes only documents does not run the full CI, never stays pending, and leaves the pull request mergeable. Code changes still run the full CI. A documents commit never makes a red, cancelled or unfinished state look green.

1. **Documents** are any Markdown file, everything under `docs/`, and `LICENSE`. Workflows, scripts, sources, resources, build files and lock files are code.
2. **The job `changes`** (`ubuntu-latest`, permissions `contents: read` and `actions: write`, `actions/checkout` with `fetch-depth: 0`) starts the workflow. Its first step after the checkout is the merge-conflict gate (pull requests only, section above), then the decision (`id: decide`): `bash Tests/ci-changes.sh ci.yml >> "$GITHUB_OUTPUT"` with `GH_TOKEN` and `HEAD_SHA`. The no-images guard comes after it, because a documents-only change that adds `docs/assets/x.png` would otherwise skip the guard with the other jobs. For the same reason `Tests/test-release-bump.sh`, `Tests/check-spm-podspec-parity.sh` and `Tests/check-doc-links.sh` (the links of the task log), which read `README.md`, `docs/`, the skills and `LICENSE`, also run there, only when `code == 'false'`; a code change runs them in the shellcheck job (the link check through `Tests/test-local-ci-scripts.sh`), so that their failure does not skip the builds.
3. **`Tests/ci-changes.sh`** (owner, 2026-12-04) prints `code=false` only when some commit within the last 50 of the head's history (every parent, the head itself included) has a successful completed run of this workflow and the head differs from it in documents only, or not at all. Every such green commit is tried, not only the nearest. Code that no green run tested is never skipped. No green commit, or `workflow_dispatch`, means `code=true`. Known limitation: when a pull request's base received code after the pull request went green, a documents-only push to that pull request is still skipped; the run of the base branch after the merge tests the combination. Also: a green pull-request run tests the merge of the head into the base, so the head's own tree counts as green although it was not tested alone.
4. **`Tests/ci-docs-only.sh <reference> <head>`** uses `git diff --no-renames --name-only`, so moving code into `docs/` or renaming it to `.md` still counts as code. An empty, all-zero or unknown reference, or no change, gives `docs_only=false`; the identical-files case is decided in `ci-changes.sh`.
5. **Every other job** has `needs: changes` and `if: needs.changes.outputs.code == 'true'` on the job, never only on its steps. A job skipped by its job-level `if` needs no runner and reports success, so required checks pass; a job whose steps are skipped still waits for a macOS runner.
6. **No workflow-level `concurrency`** with `cancel-in-progress: false`: it keeps a whole new run, `changes` included, pending behind an older run. Concurrency is on each macOS job, and a skipped job gets a group of its own run: `group: ${{ needs.changes.outputs.code == 'true' && format('ci-{0}-<job>', github.ref) || format('ci-skip-{0}-<job>', github.run_id) }}`, `cancel-in-progress: false`.
7. **No matrix job** behind the `if` when its checks are required: a skipped matrix job reports one check with the unexpanded name. `Lifecycle tests` is two jobs, `lifecycle-debug` and `lifecycle-release`, with the fixed names `Lifecycle tests (debug)` and `Lifecycle tests (release)`.
8. **No skip marker** (`[skip ci]`, `[ci skip]`, `[no ci]`, and the like) in a commit message: the job `changes` is the only way to skip.
9. **Never cancel a documents-only run or the head's run:** a cancelled job fails its required check and blocks the merge. Cancel only superseded runs of code commits, and re-run a run cancelled by mistake.
10. **Required checks.** The job names are unchanged. Which checks the branch rules require, and whether only `changes (documents only?)` should stay required, is the owner's decision.

Check list (run before you report): `bash Tests/test-ci-changes.sh` (all cases pass), `shellcheck` the scripts, parse every workflow as YAML, and replay a real run with the commits its `changes` log names.

## Stale runs: check at every commit (owner, 2026-12-04)

- **When:** after every push (a commit affects no run until it is pushed), and when a pull request is closed or merged.
- **What to check:** the queued, pending and running runs, the same pull request first, then every other open pull request, then branches of closed ones.
- **Stale:** a `ci.yml` run on a superseded commit, or on the branch of a closed or merged pull request. It holds the per-ref concurrency group, so the head's macOS jobs wait behind it.
- **Never cancel:** the head run of an open pull request or of `master`, any `release.yml` run, a documents-only run, a manual run the owner started.
- **Who:** cancel superseded runs of your own pull request yourself. For anything else, give the owner one line, `! gh run cancel <id>; gh run cancel <id>`, with the branch and commit of each. A run id that returns 404 belongs to another repository: pass it back unchanged.
- **Unknown state** (an API error such as HTTP 502): cancel nothing, say so, retry.

