---
name: cyl-ci-wait
description: What to do every time you wait for CI results in this repository. Run the local equivalent of the CI jobs, then debug and fix failures. Read before you wait for a GitHub run, and when a GitHub check is queued, pending or missing. Query CI through the GitHub MCP, never an unauthenticated curl.
---

# Waiting for CI

The rule is the `ci-cd` tag of `AGENTS.md` (section "While you wait"). When they disagree, `AGENTS.md` wins; fix this file.

## Checklist

0. Read `docs/instructions/ci-cd.md` in full first (owner, 2026-12-07), every time, then go on. Report local CI before GitHub CI in an Item / State table (that file, "Report local CI before GitHub CI").
1. Push the commit (the job `remote` fetches it from GitHub), then note the head SHA.
2. Run `bash Tests/run-local-ci.sh <sha>` in the background. It uses a fresh clone, clean derived data and its own simulators (`cyl-cdbe-*`); it prints `<job> exit=<code>` per job and `ALL DONE`. Logs: `$BASE/logs/<job>.log`.
3. Read every job with a non-zero exit. Fix the cause, commit, push, run the failed job again. To tell whether your change caused it, run the same job on a clean `master`.
4. Check that GitHub shows checks for the head: `pull_request_read` (`get_check_runs`). A macOS job can stay queued for hours, or end with "not acquired by Runner"; re-run it. Never cancel the run of the head.
5. A job that failed only because of the network (for example Maven Central `429`, or a runner that was not acquired) is run again with `gh run rerun <id> --failed`. A failure caused by the code is fixed first.
6. Watch the GitHub run of the head for up to one hour, in a background command that polls every 15 to 60 seconds, and keep fixing: read each failed job (`gh run view <id> --log-failed`), fix, push, watch the new run. Stop when every job is green or the hour is over; then report the jobs still queued or running.
7. The `example` job resolves through SwiftPM (committed link `.example-packages/`); use fresh derived data so that a cached package does not hide an upstream change.
   (2026-12-06: the link is a folder reference in the Example project.)
8. A push or pull request that changes only documents (any Markdown file, `docs/`, `LICENSE`) needs no CI run: when an earlier green run covers the code, the job `changes` (`Tests/ci-changes.sh ci.yml`) and every other job is skipped at job level, so there is nothing to watch. The full rule is `docs/instructions/ci-cd.md`. Never cancel a documents-only run or the head's run; cancel only superseded runs of code commits.
9. Never skip CI: no skip marker in a commit message, no job disabled to get a green check.
10. Git pulls over HTTP/1.1 (tag `git`; read `.agents/skills/cyl-git/SKILL.md` in full before running git): `git -c http.version=HTTP/1.1 …`. HTTP/2 cancels the stream when the large CYLTabBarController repository is downloaded (`pod install`, `swift package resolve`, the `example` and `remote` jobs).
11. After every push, and when a pull request is closed or merged, check for stale runs and stop them or tell the owner (`docs/instructions/ci-cd.md`, "Stale runs"). "Superseded" never includes the head's run.
12. Post the local dry run as a pull request comment, one per tested head: commit SHA, macOS and Xcode versions, the `<job> exit=<code> <time>` lines, the total and the fixes between runs (`docs/instructions/ci-cd.md`, "Local CI dry run with every CI operation"). Keep fixing until every local job passes, before GitHub CI reports.
13. When a GitHub job fails, find why its local job (table below) did not: a step only in `ci.yml`, a tool or runner version, an environment variable, the network. Say it in a pull request comment, and change `ci.yml` and `Tests/run-local-ci.sh` in one commit so they check the same things.
14. When the local dry run of the head is all green, ask the advisor (without one, the default model) to review the pull request; post the review on it (summary plus one comment per finding with file, line and fix, or "no findings"). Fix each accepted finding, push (steps 2 and 12 run again), and reply to every review comment with the commit SHA or the reason it was not taken (`docs/instructions/ci-cd.md`, step 6). One review per pull request; a new review only when the fix commits change code, not only documents.

## Jobs and where they run

| CI job | Local job in `Tests/run-local-ci.sh` |
| :-- | :-- |
| shellcheck (and the two guards) | `shellcheck`, `guards` |
| SPM + Example build | `consumers`, `spm`, `example` |
| SPM remote consumer | `remote` |
| SwiftPM package (release check) | `spm-release` |
| Carthage | `carthage` |
| SPM + Example build (Flutter iOS step) | `flutter-ios` |
| Lifecycle tests (debug, release) | `lifecycle-debug`, `lifecycle-release` |
| Node suites | `node` |
| Android | `android` |
| Flutter | `flutter` |

Add a row and a job whenever `ci.yml` gets a new job.

## Query CI through the GitHub MCP Observed in CYLSearchViewController: a watcher that polled `api.github.com` with `curl` hit the unauthenticated limit (60 requests per hour per IP, shared by every session on the machine), got an error body, and one version read the empty answer as "all finished" and reported a false result. The GitHub MCP is authenticated and was not limited.

The same rule is in the `ci-cd` tag of `AGENTS.md`.

- To read the state of CI (workflow runs, jobs, job logs, check runs, pull request status, branch protection, rulesets, run cancel or re-run), use the GitHub MCP tools first: `actions_list`, `actions_get`, `get_job_logs`, `pull_request_read` (`get_status`, `get_check_runs`), `list_branches`, `actions_run_trigger`. Do not use `curl`, WebFetch or the unauthenticated REST API for this.
- `curl` against `api.github.com` is allowed only when the MCP cannot answer, and then with a token (`GH_TOKEN`) and never in a loop faster than one request per 60 seconds. An answer without the expected field (for example no `workflow_runs`), an HTTP 403 or 429, or an empty body means UNKNOWN. UNKNOWN is never "finished", never "green" and never "no failure": report it and retry through the MCP.
- A background watcher (Monitor with an until loop) must not decide from a bare `curl` answer. It may only (a) poll slowly with a token and treat any error as UNKNOWN, or (b) just notify when a time limit has passed, after which the agent asks the MCP. The final answer about a run always comes from an MCP call made in the agent's own turn.
- In CI workflow files, `gh api` with `GH_TOKEN: ${{ github.token }}` is fine (the job token has its own limit).
- When a result looks surprising (a job "finished" in a minute, a count of zero), check it once through the MCP before reporting.
