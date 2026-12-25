# Releasing CYLDeallocBlockExecutor

Owner-ordered 2026-12-02. The script is [`scripts/release.sh`](../scripts/release.sh), adapted from `scripts/pod-lint.sh` of CYLTabBarController. Merging, tagging and publishing are the owner's decisions; the script never merges or tags. Since 2026-12-06 (owner) it does tag, in both repositories, with `tag`, which is run only on the owner's order.

## Flow

1. `sh scripts/release.sh bump <x.y.z>` on a branch from `master`: sets `s.version` in `CYLDeallocBlockExecutor.podspec`, the SPM `from:` versions and CocoaPods `:tag` pins in `README.md`, `docs/*.md` and `.agents/skills/*/SKILL.md`, the `version` in `.claude-plugin/plugin.json`, `MARKETING_VERSION` in the Xcode project, and the HarmonyOS package version (`oh-package.json5` and its lock file). Commit every file it lists. It also sets the `from:` in the Xcode row of `README.md` (since 2026-12-25). Set by hand, in the same pull request: the Maven, pub.dev and npm versions in the usage pages (`docs/Usage-*.md`) and the integration skill. `bump` must not write those registry lines: before the upload they would name a version the registry does not have. `Tests/test-release-bump.sh` fails while an install instruction names another version than `s.version` (`Tests/check-install-versions.sh`).
2. Pull request, CI green, merge.
3. Tag the merge commit with the same version (annotated tag) and push only that tag: `git tag -a <x.y.z> <commit> -m "..."`, `git push origin refs/tags/<x.y.z>`. **Since 2026-12-06, use `sh scripts/release.sh tag <x.y.z> [commit]` instead:** a tag is done only when the main repository and the mirror both have it. The command checks version, branch, build and mirror push access, pushes the tag to both, and compares them; run it again to repair a missing mirror tag. `sh scripts/release.sh check-tags <x.y.z>` only compares. The mirror starts at 1.4.0; older tags are not mirrored.
4. The workflow `.github/workflows/release.yml` runs on the tag, or run it by hand: `sh scripts/release.sh publish <x.y.z>`.

## What `publish <tag>` does

| Step | Command | Fails when |
| :-- | :-- | :-- |
| 1. Check | `check-tag <tag>` | the tag is not `s.version`, or is not on `origin` |
| 2. Package (replaces `pod lib lint`) | `spm <tag>` | the manifest does not load, or Debug or Release does not build for simulator or device |
| 3. GitHub Release | `gh release create <tag> --verify-tag --generate-notes` | the tag is missing; an existing release is kept |
| 4. Carthage binary | `xcframework`, `gh release upload` | Carthage cannot build the tag |
| 5. Mirror | `mirror <tag>` | no push access to the mirror |
| 6. Verify | `verify-spm <tag>` | a cold consumer cannot build with the tag |

The SwiftPM source mirror (owner, 2026-12-03): `bash scripts/release.sh mirror <tag>` (also the last step of `publish <tag>`) copies `Package.swift`, `CYLDeallocBlockExecutor/` and `LICENSE` of the pushed tag into [CYLDeallocBlockExecutor-Swift](https://github.com/ChenYilong/CYLDeallocBlockExecutor-Swift) and tags the mirror with the same tag, over HTTP/1.1, never forced; the Release workflow runs it as its last step with the repository secret `SWIFT_MIRROR_TOKEN` (a token that can push to that repository; the job token cannot), and without the secret that step fails and says to run it locally. Dependents use `.package(url: ".../CYLDeallocBlockExecutor-Swift.git", from: "<tag>")`, and never both URLs in one graph.

The Carthage XCFramework (`scripts/release.sh xcframework`, then `gh release upload <tag> build/CYLDeallocBlockExecutor.xcframework.zip`) is optional: Carthage builds this repository from source, and the job `carthage` of `ci.yml` checks that.

## Swift Package Manager

The tag is the release: `.package(url: "https://github.com/ChenYilong/CYLDeallocBlockExecutor.git", from: "1.6.1")`. Do not move or delete a published tag.

Dependents use the mirror URL `https://github.com/ChenYilong/CYLDeallocBlockExecutor-Swift.git` with `from:` (CYLTabBarController 1.101.1 and CYLSearchViewController `master` do, checked 2026-12-09), so every graph names one URL. That is why a release always tags both repositories (`release.sh tag`). An app that uses only this library may use either URL, but not both.

## No CocoaPods publishing (2026-12-04)

Trunk is read-only since 2026-12-02 and stays at 1.4.0; the release flow runs no `pod` command. The podspec stays (CocoaPods users take later versions by git tag, and `Tests/check-spm-podspec-parity.sh` compares it); its `s.version` is still the version source.

2026-12-06: the mirror script takes the commit from the tag on `origin` and stops, before archiving, when a local tag of the same name points elsewhere.

Publishing the Android, npm and Flutter packages (and what to register and which GitHub secrets to create) is in `docs/Publishing-Platforms.md` (2026-12-06).
