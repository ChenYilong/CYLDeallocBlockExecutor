# Pull request screenshots

`.github/workflows/pr-screenshots.yml` captures the iOS Example on a pull request that needs screenshots, uploads the images as a run artifact and keeps one comment with a link to them.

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
- The images go to the run artifact `example-screenshot-home` and nowhere else. The repository's artifact retention applies, so the link stops working when the artifact expires.
- They are not shown inside the comment: GitHub comments can only show an image that has a public URL, and the `assets` rule of `AGENTS.md` keeps screenshots out of this repository (decided 2026-12-30).

| File | Job it serves |
| :-- | :-- |
| `scripts/pr-screenshots-needed.sh` | decides whether to capture |
| `scripts/ci-screenshots.sh` | builds, launches and captures (also runs on a Mac: `bash scripts/ci-screenshots.sh <output folder>`) |
| `scripts/pr-screenshots-comment.sh` | creates or updates the comment marked `<!-- cyl-example-screenshots -->` |

A pull request from a fork has a read-only token: the artifact is uploaded, and the comment is skipped with a warning.

## Where this comes from

Adapted from CYLTableViewPlaceHolder (`scripts/ci-publish-screenshots.sh`, jobs `examples` and `screenshots` of its `ios.yml`). Its comment on pull request 119 has broken image URLs: the function that returns the pushed commit SHA also lets `git commit` print "On branch ci-screenshots / nothing to commit, working tree clean" to the same output, so that text lands inside each URL. Here, a script whose output is read prints only the value (messages go to stderr), and the comment script checks that every link is one line of the expected form before it posts.

## Task log

### TODO (2026-12-30)

Owner's request, sent through the coordinator session: learn how CYLTableViewPlaceHolder posts screenshots to pull requests as comments (reference: <https://github.com/ChenYilong/CYLTableViewPlaceHolder/pull/119#issuecomment-8142608989>), then "add a git bot, add a git action, and commit comments on PRs which need screenshots".

### DONE (2026-12-30)

Added the workflow and the three scripts above. Decision (coordinator, 2026-12-30): artifacts only, no images in this repository, no token.

Checked on Windows: the workflow parses as YAML and passes `actionlint` 1.7.12; the scripts pass `shellcheck` 0.11.0; `pr-screenshots-needed.sh` and `pr-screenshots-comment.sh` behave as described, the latter with a stub `gh`. Not checked: `ci-screenshots.sh` (needs macOS) and any run on GitHub.

Added 2026-12-30 on macOS: the Log tab, and a fixed device choice after the run at `ea26fa4` picked the iPhone Duo and failed. `ci-screenshots.sh` run on a Mac (Xcode 27.2): exit 0, four images. Not checked: a run on GitHub.
