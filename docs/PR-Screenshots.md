# Pull request screenshots

`.github/workflows/pr-screenshots.yml` captures the iOS Example on a pull request that needs screenshots, uploads the images as a run artifact and to the image repository, and keeps one comment that shows them.

## When a pull request needs screenshots

The pull request is not a draft, and at least one of these is true:

- it has the label `needs-screenshots`;
- it changes `Example/` or `.examples/CYLDeallocBlockExecutor-Example.xcodeproj/`;
- it changes the screenshot workflow or its scripts.

The library has no UI, so a change to its sources alone does not count. Drafts run nothing, as in the CI rule (`docs/instructions/ci-cd.md`); marking the pull request ready starts the run.

The label must exist in the repository before anybody can add it (`gh label create needs-screenshots`).

## What is captured, and where it goes

- `Home-light.png`, `Home-dark.png`, `Log-light.png` and `Log-dark.png`: the Home and Log tabs of the Example, on a simulator that the script creates and deletes. The Log tab is opened with the launch argument `-cylDemoTab 1`.
- The simulator is the newest plain or Pro iPhone. The iPhone Duo is left out: it has two screens, and the screenshot command then fails.
- Other screens need a tap, and the Example has no UI test, so they are not captured.
- The images go to the run artifact `example-screenshot-home` (kept as long as the repository keeps artifacts) and to the image repository.
- Image repository: <https://github.com/ChenYilong/ChenYilong>, branch `master`, `CYLDeallocBlockExecutor/docs/assets/pr-<number>/<name>.png`, one commit per run. A later run of the same pull request replaces the files. Nothing is committed to this repository (the `assets` rule of `AGENTS.md`).
- The token for that repository is the Actions secret `SWIFT_MIRROR_TOKEN` of this repository (owner, 2026-12-30); it needs contents write on the image repository. Only the upload step of the `comment` job gets it.
- The comment has the layout of CollectionViewClassifyMenu's screenshot comment: the commit and the run on the first line under the heading, then one HTML table with the four images, the name under each image, 180 px wide (from `raw.githubusercontent.com`), then the artifact link. It is created once and then updated in place.

| File | Job it serves |
| :-- | :-- |
| `scripts/pr-screenshots-needed.sh` | decides whether to capture |
| `scripts/ci-screenshots.sh` | builds, launches and captures (also runs on a Mac: `bash scripts/ci-screenshots.sh <output folder>`) |
| `scripts/pr-screenshots-upload.sh` | commits the four images to the image repository |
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

Owner's message in the room "CYLDeallocBlockExecutor(Windows&macOS)", verbatim:

> CHECK WHY NOT our GIT-BOT APPEND SCREENSHOT format IN PR AS COMMENTS. Please see https://github.com/ChenYilong/CollectionViewClassifyMenu/pull/121#issuecomment-8271129003. Check this project, learn from CVCM, get the right script, post screenshot which is related to this PR, then post on the PR as comments.

Plan: find why pull request 118 got no comment and why the comment of pull request 110 did not change, compare the layout with CollectionViewClassifyMenu (CVCM), and make the comment follow CVCM's layout. Nothing is pushed or posted in this task.

### DONE (2027-01-02)

Findings, from the workflow runs and the comments (read only, nothing re-run):

- Pull request 118 got no comment by design. Its changed files (`docs/Free-RAM.md`, `docs/Lifecycle-Callbacks.md`, `scripts/free-ram/free-ram-macos.sh`) match no rule of `scripts/pr-screenshots-needed.sh`. The decide job logged `no label and no Example or screenshot tooling change` (runs 52979534349 and 52982046478), so the capture and comment jobs were skipped. CVCM's own rule would also skip a change like this.
- Pull request 110 was updated in place, not appended and not skipped. Run 52947512120 committed the images (`8f31595327`, 12:34:02Z) and patched comment 8245118240 (12:34:04Z, head `ffb8f15`). The capture job started about two hours after the decide job (10:24Z to 12:23Z), so the update came late.
- CVCM's comment comes from `scripts/ci-screenshot-comment.sh` in its `ios.yml`. It has 54 images, its own marker, and the same update-in-place logic.

Changed: the comment follows CVCM's layout. The commit and the run are on the first line under the heading, then one HTML table with the four images, the name under each image, 180 px wide, then the footnote and the artifact link. The script prints `Created the comment` or `Updated comment <id>`.

Kept on purpose: the marker `<!-- cyl-example-screenshots -->`, the folder `pr-<number>/`, the `?v=` suffix of the links, no shrinking of the images, no link to the image commit, and the `needs-screenshots` label.

Not done: no push, no comment on a pull request, no image upload, no iOS capture. Open for the Mac side: the change in pull request 110 is in the leading and trailing safe area, which only shows in landscape, so the existing portrait Home images do not show it.

### TODO (2027-01-02, item 197)

Owner approved item 197 (answers recorded on the item, event e5799), as the coordinator relayed it: (1) push `fix/pr-screenshot-comment` and open a pull request for the new comment layout; (2) update the comment of pull request 110 to the new layout now. The pull request is a draft, so it runs no CI and no screenshot job; marking it ready starts both.

### DONE (2027-01-02, item 197)

- The branch `fix/pr-screenshot-comment` is pushed, and pull request 120 is open as a draft against `master`. `origin/master` was at `0b95110` when checked, so no merge was needed.
- The comment of pull request 110 (id 8245118240, author github-actions[bot], marker `<!-- cyl-example-screenshots -->`) was updated in place from the rendered body. The read-back shows the same id, one commit line, one table with the four images, and image links with `?v=ffb8f15`.
- The local CI dry run on the pushed head ran on Windows: 2 passed, 8 failed, 7 not started. The missing tools are Xcode, Swift, Carthage, Flutter, the simulators and the Android SDK, and the pinned ast-grep and swiftlint have no MINGW64 build. The two scripts pass ShellCheck and the documentation link check passes. The result is a comment on pull request 120.
- Not done: GitHub CI (the pull request is a draft, so it runs nothing), and the iOS jobs on a macOS session. Marking pull request 120 ready starts the CI and the screenshot workflow.
