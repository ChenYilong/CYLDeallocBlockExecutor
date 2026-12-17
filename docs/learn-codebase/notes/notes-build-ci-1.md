> **Not reviewed.** AI-generated notes on commit 9dc7539, read 2026-12-16; unverified unless marked reproduced.

# Build, CI, release and scripts

Evidence labels: **reproduced** (I ran it this session), **read only** (read in the file, not run), **unverified**. Changed since the earlier notes (commit 505d187): CI was rewritten, the release and publish flows and the mirror sync are new.

## CI (.github/workflows/ci.yml): pull requests, pushes to master, manual [read only]
| Job (name) | Runner | What it does |
|---|---|---|
| changes | ubuntu | `Tests/ci-changes.sh ci.yml` decides `code=true/false`; then runs `Tests/check-no-docs-images.sh` (ci.yml:28-51) |
| shellcheck | ubuntu | `shellcheck Tests/*.sh scripts/release.sh`, no-images guard, `Tests/check-spm-podspec-parity.sh` (:53-67) |
| build (SPM + Example build) | MACOS_RUNNER or macos-26 | package from a copy with SWIFT_TREAT_WARNINGS_AS_ERRORS; `Tests/check-spm-consumers.sh` (Swift, Objective-C, Swift 6 consumers by path); Example project `.examples/CYLDeallocBlockExecutor-Example.xcodeproj`; Flutter example `flutter build ios --simulator --debug` and `test ! -e ios/Podfile` (:69-114) |
| spm-remote-consumer | macOS | cold consumer by URL and revision (`Tests/check-spm-remote-consumer.sh`) (:118-135) |
| carthage | macOS | xcframework build; fails if Carthage resolved any Swift package (:137-176) |
| spm-package | macos-26 (hard-coded, not the variable, :186) | `sh scripts/release.sh spm HEAD`: Debug and Release, simulator and device |
| lifecycle-debug, lifecycle-release | macOS | boot an iPhone simulator, `Tests/run-lifecycle-tests.sh <UDID>`; two fixed jobs, no matrix |
| node-suites | ubuntu, Node 22 | `Tests/check-no-dependencies.mjs`, RN, HarmonyOS, Mini Program suites |
| android | ubuntu, Java 21 | `:core:test :binding:testDebugUnitTest` |
| flutter | ubuntu | pub get, analyze, test (in `Flutter/`) |
- The old `lint` job (`pod lib lint`) is gone: no CocoaPods step in ci.yml (grep for "pod lib lint" in .github, Tests/*.sh and scripts/release.sh finds only a comment in Tests/check-spm-podspec-parity.sh:33) [reproduced].
- Every job except `changes` has the job-level `if: needs.changes.outputs.code == 'true'`. No workflow-level concurrency; each macOS job has a group `ci-<ref>-<job>` (or `ci-skip-<run id>-<job>` when skipped), `cancel-in-progress: false`. node-suites, android and flutter have no concurrency group [read only].
- Stale: the comment "Written without a CI run" over node-suites (ci.yml:258) still stands although the Node suites ran green earlier.
- Repository variable `MACOS_RUNNER` replaces the macOS image (not for spm-package).
- Local-vs-CI gaps [read only]: CI Android uses Java 21 (ci.yml:286), `Tests/run-local-ci.sh:66` uses JDK 17 (jitpack and the Maven publish use 17); the local run has no `changes` job; shellcheck covers only `Tests/*.sh` and `scripts/release.sh`, so `scripts/sync-swift-mirror.sh`, `scripts/publish-platforms.sh` and `scripts/free-ram/*.sh` are not checked in CI (I ran shellcheck on them: clean, reproduced).

## Documents-only skip (Tests/ci-changes.sh, Tests/ci-docs-only.sh, Tests/test-ci-changes.sh)
- `ci-docs-only.sh <ref> <head>`: documents are `*.md`, `docs/`, `LICENSE`; uses `git diff --no-renames`, so code moved into docs/ counts as code; unknown or all-zero reference gives false (ci-docs-only.sh:11-22).
- `ci-changes.sh`: manual run, unknown head, or no green commit in the last 50 gives `code=true`. `code=false` only when some commit in the head's history has a green completed run of the same workflow and the diff to it is documents only or empty (ci-changes.sh:19-37). Needs `gh`, GH_TOKEN, GITHUB_REPOSITORY.
- `bash Tests/test-ci-changes.sh`: all listed cases ok (a, a2, b..i, manual run, script renamed into docs/) [reproduced].
- Limit stated in docs/instructions/ci-cd.md: a pull request whose base received code after it went green can still skip on a documents-only push.

## Local CI (Tests/run-local-ci.sh) [read only, not run: needs simulators and Xcode]
Fresh clone at the commit (needs the commit pushed for the `remote` job), one line per job: shellcheck, node, guards, consumers, spm, remote, spm-release, carthage, carthage-no-packages, example, flutter-ios, lifecycle-debug and -release, android, flutter. Own simulators are named cyl-cdbe-*, created from fixed device and runtime identifiers (iPhone 18 Pro, iOS 27.2: ci-wait skill expects these to exist) and deleted at the end. The script has no execute bit; run with `bash` (file mode 644, reproduced).

## Lifecycle test script (Tests/run-lifecycle-tests.sh)
Now also builds an Objective-C compatibility object: typecheck of the library with `-emit-objc-header-path`, `clang -fobjc-arc -fmodules -Wall -Werror` of `Tests/LifecycleTests/CYLObjCCompatTests.m`, then swiftc links it with the library and `main.swift`; module name must be CYLDeallocBlockExecutor (lines 13-26 of the diff). A launch that fails no longer ends the script (`|| true`); the RESULT lines decide and the newest crash report is printed. Two launches: normal, and `-exchangeFirst`. [read only]

## Release flow (scripts/release.sh, .github/workflows/release.yml) [read only]
- Commands: version, check-tag, bump, spm, verify-spm, github-release, xcframework, mirror, tag, check-tags, publish (release.sh:1-22, :224-244).
- Flow: `bump x.y.z` on a branch (sets s.version and `from:` in README.md and docs/*.md, release.sh:60-96) -> pull request, CI -> merge -> owner runs `tag x.y.z` (tags main repository and mirror, checks write access first, builds the package, never moves a published tag, :195-222) -> Release workflow.
- release.yml triggers on tags `[0-9]+.[0-9]+.[0-9]+` and on manual dispatch with an existing tag. Steps in order: check-tag, mirror sync (secret SWIFT_MIRROR_TOKEN; fails with the by-hand command when empty), spm build, GitHub Release (generated notes), Carthage xcframework zip uploaded, cold verify-spm of main and mirror (:44-75). Nothing goes to CocoaPods; the podspec stays for git-tag users.
- `bump` only touches `README.md` and `docs/*.md` and only lines that follow the main-repository URL (release.sh:83-86). It never touches `.agents/skills/**`, so the pinned versions in the integration skill go stale at each release (finding F-CI-1).
- Latest tags: 1.5.2, 1.5.1, 1.5.0, 1.4.1, 1.4.0; s.version is 1.5.2 (podspec line 3) [reproduced].

## Swift mirror (scripts/sync-swift-mirror.sh, scripts/swift-mirror-README.md) [read only]
- Source of the mirror commit is origin's tag, never a local tag (:21-36). Copies `Package.swift`, `CYLDeallocBlockExecutor/`, `LICENSE`, plus `.agents/skills` and `.claude-plugin` when the tag has them (:43-47), `rsync --delete`, writes the mirror README from the template with @TAG@ and @SHA@, commits, annotated-tags, pushes atomically; a lost race is accepted if the remote tag message names the same SHA (:72-81). A GitHub release is created on the mirror.
- If the mirror tag already exists the script exits 0 doing nothing (:54-57): skills cannot be added to an old tag. In this repository tag 1.5.2 holds `.agents/skills` but not `.claude-plugin` (`git cat-file -e`, reproduced). Whether the mirror's 1.5.2 holds the skills depends on which script version synced it: unverified.
- All eight skills are copied (about 60 KB with the manifests), not only the integrator skill; the plugin exposes one (see notes-repo-rules-1.md).

## Platform publishing (publish-platforms.yml, scripts/publish-platforms.sh) [read only]
- Same tag trigger as release.yml, independent of it: a failed iOS release does not stop npm or Maven. Job `check` (tag equals s.version), then android (Maven Central, Java 17, secrets MAVEN_CENTRAL_USERNAME/PASSWORD, SIGNING_KEY/PASSWORD), npm-react-native and npm-mini-program (Node 24, OIDC trusted publishing, NPM_TOKEN fallback), pub-dev (only when variable PUB_DEV_ENABLED is 'true'; pub.dev accepts only a tag-push run). All run in environment `release` (required reviewer).
- Package names: Maven group io.github.chenyilong, artifacts cyl-dealloc-block-executor-core and -android; npm cyl-dealloc-block-executor-react-native and cyl-dealloc-block-executor-miniprogram; pub cyl_dealloc_block_executor; HarmonyOS is by hand (ohpm name cyl-dealloc-block-executor) (script :22-25, :182-188). First run: tag 1.5.0 (workflow header).
- Each platform asks its registry first and does nothing if the version exists. Packages are staged in a temporary copy with the tag version; tracked version fields stay at 1.4.0 on purpose (notes-config-1.md). The npm step unpacks the tarball and checks that every relative import resolves.
- Whether the registry packages are live and installable: unverified (no network check run).

## Other scripts [listing only, not read in full]
- `scripts/free-ram/*` (macOS and Windows RAM, display, simulator and emulator helpers), `scripts/check-claude-mem.py` (read-only claude-mem health check; see docs/instructions/memory.md).

## Packaging
- podspec 1.5.2, Package.swift tools 5.9, iOS 15. jitpack.yml builds the Android modules with JDK 17; its comment now points at docs/Cross-Platform-API.md for run results (the "not run yet" note was removed, jitpack.yml:1-2).
- Offline Robolectric: set `CYL_ROBOLECTRIC_DIR`; the runtime jar comes from a Maven Central mirror because shared CI runners got HTTP 429.

## Local test commands
```
cd ReactNative && node --test "test/*.test.ts"
cd HarmonyOS && node --import ./test/register.mjs --test "test/*.test.ts"
cd MiniProgram && node --test "test/*.test.js"
cd Android && ./gradlew :core:test :binding:testDebugUnitTest
cd Flutter && flutter pub get && flutter analyze && flutter test
bash Tests/run-lifecycle-tests.sh <simulator UDID>      # CYL_TEST_CONFIGURATION=release for the release run
sh scripts/release.sh spm HEAD
bash Tests/test-ci-changes.sh
```

## Test handoff (docs/Test-Handoff.md) [doc, carried over, not re-checked]
- Owner rule: write code statically, then test everything in one pass per platform.
- Round 19 (2026-11-27) lists remaining runs: iOS animated badges pause/resume, Example-Rive, RN memory warning, Flutter animationsPaused on an emulator, HarmonyOS memory level, Android second-machine run, Mini Program DevTools. I did not check whether any row has since been run.
- Owner only: the tag and registry pushes, PR merge order, real devices.
