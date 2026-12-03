# Releasing CYLDeallocBlockExecutor

Owner-ordered 2026-12-02. The script is [`scripts/release.sh`](../scripts/release.sh), adapted from `scripts/pod-lint.sh` of CYLTabBarController. Merging, tagging and publishing are the owner's decisions; the script never merges or tags.

## Flow

1. `sh scripts/release.sh bump <x.y.z>` on a branch from `master`: sets `s.version` in `CYLDeallocBlockExecutor.podspec` and the SPM `from:` version in `README.md` and `docs/*.md`.
2. Pull request, CI green, merge.
3. Tag the merge commit with the same version (annotated tag) and push only that tag: `git tag -a <x.y.z> <commit> -m "..."`, `git push origin refs/tags/<x.y.z>`.
4. The workflow `.github/workflows/release.yml` runs on the tag (it needs the repository secret `COCOAPODS_TRUNK_TOKEN`), or run it by hand on a machine with a CocoaPods trunk session: `sh scripts/release.sh publish <x.y.z>`.

## What `publish <tag>` does

| Step | Command | Fails when |
| :-- | :-- | :-- |
| 1. Check | `check-tag <tag>` | the tag is not `s.version`, or is not on `origin` |
| 2. Lint | `pod lib lint --allow-warnings` | the podspec does not lint |
| 3. CocoaPods | `pod trunk push --allow-warnings` | no trunk session (`pod trunk me`) or the version already exists |
| 4. GitHub Release | `gh release create <tag> --verify-tag --generate-notes` | the tag is missing; an existing release is kept |

The SwiftPM source mirror (owner, 2026-12-03): `bash scripts/release.sh mirror <tag>` (also the last step of `publish <tag>`) copies `Package.swift`, `CYLDeallocBlockExecutor/` and `LICENSE` of the pushed tag into [CYLDeallocBlockExecutor-Swift](https://github.com/ChenYilong/CYLDeallocBlockExecutor-Swift) and tags the mirror with the same tag, over HTTP/1.1, never forced; the Release workflow runs it as its last step with the repository secret `SWIFT_MIRROR_TOKEN` (a token that can push to that repository; the job token cannot), and without the secret that step fails and says to run it locally. Dependents use `.package(url: ".../CYLDeallocBlockExecutor-Swift.git", from: "<tag>")`, and never both URLs in one graph.

The Carthage XCFramework (`scripts/release.sh xcframework`, then `gh release upload <tag> build/CYLDeallocBlockExecutor.xcframework.zip`) is optional: Carthage builds this repository from source, and the job `carthage` of `ci.yml` checks that.

## Swift Package Manager

The tag is the release: `.package(url: "https://github.com/ChenYilong/CYLDeallocBlockExecutor.git", from: "1.4.1")`. Do not move or delete a published tag.

## CocoaPods trunk is read-only (2026-12-04)

Trunk accepts no new versions since 2026-12-02, so `publish` and the Release workflow only lint the podspec; this replaces the `pod trunk push` and `COCOAPODS_TRUNK_TOKEN` lines above. Trunk stays at 1.4.0; CocoaPods users take later versions by git tag (`:git`, `:tag`).
