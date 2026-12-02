---
name: cyl-ci-wait
description: What to do every time you wait for CI results in this repository. Run the local equivalent of the CI jobs, then debug and fix failures. Read before you wait for a GitHub run, and when a GitHub check is queued, pending or missing.
---

# Waiting for CI

The rule is the `ci-cd` tag of `AGENTS.md` (section "While you wait"). When they disagree, `AGENTS.md` wins; fix this file.

## Checklist

1. Push the commit (the job `remote` fetches it from GitHub), then note the head SHA.
2. Run `bash Tests/run-local-ci.sh <sha>` in the background. It uses a fresh clone, clean derived data and its own simulators (`cyl-cdbe-*`); it prints `<job> exit=<code>` per job and `ALL DONE`. Logs: `$BASE/logs/<job>.log`.
3. Read every job with a non-zero exit. Fix the cause, commit, push, run the failed job again. To tell whether your change caused it, run the same job on a clean `master`.
4. Check that GitHub shows checks for the head: `gh pr view <n> --json statusCheckRollup`. If it shows none, the run of the head is "pending" behind an older queued run of the same branch (`concurrency` with `cancel-in-progress: false`). Cancel the runs of superseded commits, never the run of the head: `gh run cancel <id>`.
5. A job that failed only because of the network (for example Maven Central `429`, or a runner that was not acquired) is run again with `gh run rerun <id> --failed`. A failure caused by the code is fixed first.
6. Watch the GitHub run of the head for up to one hour, in a background command that polls every 15 to 60 seconds, and keep fixing: read each failed job (`gh run view <id> --log-failed`), fix, push, watch the new run. Stop when every job is green or the hour is over; then report the jobs still queued or running.
7. Before the local `example` job, clear the CocoaPods cache (`pod cache clean --all`, remove `~/Library/Caches/CocoaPods/Pods/External`): an upstream history rewrite removes pinned commits, and the cache hides it.
8. A push that changes only documents (any Markdown file, `docs/`, `LICENSE`) needs no CI run: the job `changes` decides with `Tests/ci-docs-only.sh <before> <head>` and the other jobs show `skipped`. A documents-only push on top of a red or cancelled run still runs CI. Do not wait for a run that was skipped by this rule.
9. Never skip CI: no skip marker in a commit message, no job disabled to get a green check.

## Jobs and where they run

| CI job | Local job in `Tests/run-local-ci.sh` |
| :-- | :-- |
| shellcheck (and the two guards) | `shellcheck`, `guards` |
| SPM + Example build | `consumers`, `spm`, `example` |
| SPM remote consumer | `remote` |
| Carthage | `carthage` |
| pod lib lint | `lint` |
| Lifecycle tests (debug, release) | `lifecycle-debug`, `lifecycle-release` |
| Node suites | `node` |
| Android | `android` |
| Flutter | `flutter` |

Add a row and a job whenever `ci.yml` gets a new job.
