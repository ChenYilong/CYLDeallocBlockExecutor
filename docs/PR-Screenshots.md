# Pull request screenshots

`.github/workflows/pr-screenshots.yml` captures the iOS Example on a pull request that needs screenshots, uploads the images as a run artifact and to the image repository, and keeps one comment that shows them.

## When a pull request needs screenshots

The pull request is not a draft, and at least one of these is true:

- it has the label `needs-screenshots`;
- it changes `Example/` or `.examples/CYLDeallocBlockExecutor-Example.xcodeproj/`;
- it changes the screenshot workflow or its scripts.

The library has no UI, so a change to its sources alone does not count. Drafts run nothing, as in the CI rule (`docs/instructions/ci-cd.md`); marking the pull request ready starts the run.

The label `needs-screenshots` exists in the repository (created on 2027-01-02). Before that it did not, so nobody could add it and the label trigger could not be used.

## What is captured, and where it goes

- `Home-light.png`, `Home-dark.png`, `Log-light.png` and `Log-dark.png`: the Home and Log tabs of the Example, on a simulator that the script creates and deletes. The Log tab is opened with the launch argument `-cylDemoTab 1`.
- The simulator is the newest plain or Pro iPhone. The iPhone Duo is left out: it has two screens, and the screenshot command then fails.
- Other screens need a tap, and the Example has no UI test, so they are not captured.
- The images go to the run artifact `example-screenshot-home` (kept as long as the repository keeps artifacts) and to the image repository.
- Image repository: <https://github.com/ChenYilong/ChenYilong>, branch `master`, `CYLDeallocBlockExecutor/docs/assets/ci-pr-<number>-<name>.png` (the names of CollectionViewClassifyMenu's screenshots), one commit per run that changes a picture; an unchanged run makes no commit and links the current head. A later run of the same pull request replaces the files; a run whose commit is no longer the pull request head uploads nothing. The folders `pr-110/` and `pr-115/` of earlier runs stay. Nothing is committed to this repository (the `assets` rule of `AGENTS.md`).
- The token for that repository is the Actions secret `SWIFT_MIRROR_TOKEN` of this repository (owner, 2026-12-30); it needs contents write on the image repository. Only the upload step of the `comment` job gets it. The same step also gets the job's own token (`PR_TOKEN`), which only reads the head of the pull request.
- The comment has CollectionViewClassifyMenu's layout (its `scripts/ci-screenshot-comment.sh`): the heading `### Example screenshots`, the commit and the run, an HTML table of the four images with the name under each (four per row), and a footer with the artifact and the image repository commit. The images come from `raw.githubusercontent.com` with `?v=<first 7 characters of the image repository commit>`; CollectionViewClassifyMenu has no `?v=`, a deliberate difference: new pictures get new links, so GitHub's image cache does not keep the old ones. (The first version keyed `?v=` on the pull request head; a re-run of the same head with new pictures then kept the old links. Found by review on 2027-01-02.) The upload step reads the pull request head with the job's token before its first call to the image repository, and uploads only if the head is still the run's commit at that read. A superseded run makes no blob, tree, commit or ref call, and its comment step writes no comment and no job summary. A head that moves after that read is left to the run of the new head: the comment job runs one at a time per pull request (its concurrency group), and the newer run uploads after this one, so a superseded run cannot leave its pictures in place of a newer head's. (Found by the post-merge review of PR 119: the upload ran before the head check, so a re-run of an older run replaced the pictures of the newer head.)

| File | Job it serves |
| :-- | :-- |
| `scripts/pr-screenshots-needed.sh` | decides whether to capture |
| `scripts/ci-screenshots.sh` | builds, launches and captures (also runs on a Mac: `bash scripts/ci-screenshots.sh <output folder>`) |
| `scripts/pr-screenshots-upload.sh` | commits the four images to the image repository, after it reads the pull request head (a superseded run uploads nothing) |
| `scripts/pr-screenshots-comment.sh` | creates or updates the comment marked `<!-- cyl-example-screenshots -->` |

A pull request from a fork gets no secret and has a read-only token: the artifact is uploaded, the image upload is skipped with a message, and GitHub refuses the comment, so it is skipped with a warning. If the secret is empty in this repository, the comment is posted with the links and no images. If the upload fails, the comment is posted the same way and the job fails.

## Where this comes from

Adapted from CYLTableViewPlaceHolder (`scripts/ci-publish-screenshots.sh`, jobs `examples` and `screenshots` of its `ios.yml`). Its comment on pull request 119 has broken image URLs: the function that returns the pushed commit SHA also lets `git commit` print "On branch ci-screenshots / nothing to commit, working tree clean" to the same output, so that text lands inside each URL. Here, a script whose output is read prints only the value (messages go to stderr), and the comment script checks that every link is one line of the expected form before it posts.

## Task log

### TODO (2026-12-30)

Owner's request, sent through the coordinator session: learn how CYLTableViewPlaceHolder posts screenshots to pull requests as comments (reference: <https://github.com/ChenYilong/CYLTableViewPlaceHolder/pull/119#issuecomment-8142608989>), then "add a git bot, add a git action, and commit comments on PRs which need screenshots".

### DONE (2026-12-30)

Added the workflow and the three scripts above. Decision (coordinator, 2026-12-30): artifacts only, no images in this repository, no token.

Checked on Windows: the workflow parses as YAML and passes `actionlint` 1.7.12; the scripts pass `shellcheck` 0.11.0; `pr-screenshots-needed.sh` and `pr-screenshots-comment.sh` behave as described, the latter with a stub `gh`. Not checked: `ci-screenshots.sh` (needs macOS) and any run on GitHub.

Added 2026-12-30 on macOS: the Log tab, and a fixed device choice after the run at `ea26fa4` picked the iPhone Duo and failed. `ci-screenshots.sh` run on a Mac (Xcode 27.2): exit 0, four images. Not checked: a run on GitHub.

Changed 2026-12-30: the owner asked to use `SWIFT_MIRROR_TOKEN` as the token of the image repository. This replaces the "artifacts only" decision above: the images are uploaded there and shown in the comment. Checked on Windows: YAML parse, `actionlint`, `shellcheck`, the upload and comment scripts with a stub `gh`. Not checked: a run on GitHub, so also not whether the token can write to the image repository.

### TODO (2027-01-02)

Owner's request, verbatim (Orca item 309): "CHECK WHY NOT our GIT-BOT APPEND SCREENSHOT format IN PR AS COMMENTS. Please see https://github.com/ChenYilong/CollectionViewClassifyMenu/pull/121#issuecomment-8271129003. Check this project, learn from CVCM, get the right script, post the screenshots related to this PR, then post on the PR as comments."

Plan: find why PRs 117 and 118 got no comment and why the comment format differs from CVCM; align the comment (HTML table, name under each image, commit and run line) and the image names (`ci-pr-<number>-<name>.png`) with CVCM; test on the pull request that carries this change (it changes the screenshot scripts, so the pipeline runs on it).

### DONE (2027-01-02)

Why PRs 117 and 118 got no comment: the rule, not a fault. The job "Needs screenshots?" of PR 118's run 52982046478 printed `no label and no Example or screenshot tooling change`, so "Capture the Example" and "Screenshot comment" were skipped. PR 117 changes only learn-codebase notes under `docs/instructions/learn-codebase/notes/`; PR 118 changes `docs/Free-RAM.md`, `docs/Lifecycle-Callbacks.md` and `scripts/free-ram/free-ram-macos.sh`. None matches the rule above. The label route was unusable because `needs-screenshots` did not exist; it was created.

Why the format differed from CollectionViewClassifyMenu: the comment was a Markdown table with the names above the images, and it had no full commit line; the images were `pr-<number>/<name>.png`. CollectionViewClassifyMenu uses an HTML table with the name under each image, `Commit <full sha>, [run]`, and a footer that links the image repository commit, with flat `ci-pr-<number>-<name>.png` files.

Changed: `scripts/pr-screenshots-comment.sh` (layout), `scripts/pr-screenshots-upload.sh` (names, prints `sha=`), `.github/workflows/pr-screenshots.yml` (passes `IMAGE_SHA` to the comment step), `Tests/test-local-ci-scripts.sh` (a pr-screenshots section with a stub `gh`), this file. Unchanged: the trigger rule, the upload through the Git Data API (no clone), the fork and no-token fallbacks, the marker.

Not changed, on purpose: the Example has two tabs (Home, Log) and one locale (`Example/Base.lproj`), so the comment shows four images; CollectionViewClassifyMenu shows about 40 screens in three locales. More screens need a screen launch argument in the Example, and a second locale needs localization. Images are not shrunk: a run is about 9.8 MB (`pr-110/`: 1.9 to 3.2 MB per file), against CollectionViewClassifyMenu's 98 MB to 8 MB. Not deleted: `pr-110/` and `pr-115/`.

Checked on macOS: `bash Tests/test-local-ci-scripts.sh`, 74 checks, 0 FAIL, the pr-screenshots section included (needed decisions, comment create, update, and fallbacks, upload paths, unchanged images, no token); `shellcheck` and `actionlint` clean. Not checked locally: the capture on a simulator (the script is unchanged) and the GitHub run; the GitHub run of the pull request that carries this change is the end-to-end test.

### TODO (2027-01-03)

Coordinator's task (Orca task `task_978ac3cbd1b0`), the first line verbatim: "Task: fix stale screenshot upload found in PR 119 review (repo ChenYilong/CYLDeallocBlockExecutor)." The review (<https://github.com/ChenYilong/CYLDeallocBlockExecutor/pull/119#pullrequestreview-6590150158>, inline comment on `scripts/pr-screenshots-comment.sh`): re-running the workflow run of an older commit uploads its pictures over `ci-pr-<number>-*.png` before the comment script checks the pull request head, so the newer head's comment can show old pictures. Plan: check the head with the job's token before the first upload call of `scripts/pr-screenshots-upload.sh`; a superseded run makes no blob, tree, commit or ref call and the comment step still writes nothing; a test in `Tests/test-local-ci-scripts.sh` that fails without the fix.

### DONE (2027-01-03)

Fixed. `scripts/pr-screenshots-upload.sh` reads the pull request head with `PR_TOKEN` (the job's token) before its first image-repository call, and prints `uploaded=false` when the head is not the run's commit. An unreadable head, a head that is not a commit, or a missing input exits 1 with no call. `scripts/pr-screenshots-comment.sh` checks the head before it writes the job summary, so a superseded run writes nothing. `.github/workflows/pr-screenshots.yml` passes `PR_TOKEN` and `HEAD_SHA` to the upload step.

Review before the push: three reviewers, each finding verified. Taken: a head that is not a commit is an error, not "superseded"; tests for a head that is not a commit, a missing repository, a bad pull request number, the fork skip before the head read, and a superseded comment without images or artifact. Reworded: the head is read once, before the first image-repository call; a head that moves later is left to the run of the new head, which waits in the concurrency group.

Checked on macOS, 2027-01-03: `bash Tests/test-local-ci-scripts.sh`: 89 ok, 0 FAIL, exit 0 (76 ok before this change). The same test file against the `origin/master` versions of the three changed files: 12 of the new `pr-screenshots` checks FAIL (a superseded run calls the image repository, writes a job summary, reads the head with the wrong token, and the workflow has no `PR_TOKEN`). The other FAIL lines of that run are outside the section; the scratch copy had no git history and its copy-based checks failed on missing files (for example `install-flutter.sh`), and I did not rerun them. `shellcheck` and `actionlint` clean; `bash Tests/check-lint.sh core`: OK. Not checked: a GitHub run. Opening the pull request starts it, and it uploads that pull request's pictures to the image repository, which is the end-to-end test.
