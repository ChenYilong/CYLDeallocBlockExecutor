# Publishing the other platforms

iOS is published by the git tag: the SwiftPM source mirror `CYLDeallocBlockExecutor-Swift` is tagged by `scripts/release.sh tag` and the Release workflow, with the repository secret `SWIFT_MIRROR_TOKEN` (`SPM-Support`, `Release`). This document does the same for the other platforms: one release tag publishes every registry, with `scripts/publish-platforms.sh` and the workflow `docs/todo/20261206/publish-platforms.yml` (to be moved to `.github/workflows/`, because agent sessions cannot push workflow files).

**Status (2026-12-06): nothing has been uploaded to any registry, and the workflow has never run.** Publishing, registering names and creating secrets are the owner's. Registry versions can never be replaced.

## What is published where

| Platform | Registry | Package | Secrets |
| --- | --- | --- | --- |
| Android | Maven Central (Central Portal) | `io.github.chenyilong:cyl-dealloc-block-executor-core` and `…-android` | 4, below |
| React Native | npm | `cyl-dealloc-block-executor` | none after the first publish (OIDC); `NPM_TOKEN` for the first one |
| Mini Program | npm | `cyl-dealloc-block-executor-miniprogram` | same as above |
| Flutter | pub.dev | `cyl_dealloc_block_executor` | none (OIDC); the first version by hand |
| HarmonyOS | OpenHarmony third-party library center (ohpm) | HAR `cyldeallocblockexecutor` | none in CI: by hand (below) |
| iOS | SwiftPM tag and mirror | `CYLDeallocBlockExecutor-Swift` | `SWIFT_MIRROR_TOKEN` (exists) |

"Gradle" users consume the Android package from Maven Central, so no Gradle key is needed: the Gradle Plugin Portal is only for Gradle plugins (keys `gradle.publish.key` and `gradle.publish.secret`), and this library is not one. JitPack keeps working from the tag with no key (`jitpack.yml`, coordinates `com.github.ChenYilong:…`). CocoaPods trunk is read-only since 2026-12-02 (`Release`).

Names checked on 2026-12-06 (free means the registry answered 404): npm `cyl-dealloc-block-executor`, `cyl-dealloc-block-executor-miniprogram` and `cyl-dealloc-block-executor-harmonyos` free; pub.dev `cyl_dealloc_block_executor` free; Maven Central path `io/github/chenyilong/` free. Names can be taken by anyone before you register: do it first.

## Secrets to create in GitHub

Settings > Environments > new environment **`release`** with yourself as required reviewer; put the secrets in the environment (a tag push then waits for your approval before four irreversible uploads). Add a tag ruleset (Settings > Rules) so that only you can create `x.y.z` tags.

| Secret | What | Needed for |
| --- | --- | --- |
| `MAVEN_CENTRAL_USERNAME` | Central Portal user token, username half | Android |
| `MAVEN_CENTRAL_PASSWORD` | Central Portal user token, password half | Android |
| `SIGNING_KEY` | armored private PGP key (`gpg --armor --export-secret-keys <id>`) | Android |
| `SIGNING_PASSWORD` | the key's passphrase | Android |
| `NPM_TOKEN` | npm granular access token, read and write, bypassing 2FA | npm, until a trusted publisher exists |
| `SWIFT_MIRROR_TOKEN` | exists already | iOS mirror |

Nothing else: pub.dev and npm (after the first publish) use GitHub's OIDC token (the jobs have `id-token: write`).

## Registration, per platform

### Maven Central (Android)
The sibling repository CYLTabBarController already publishes to Maven Central under `io.github.chenyilong` with the same secret names (`MAVEN_CENTRAL_USERNAME`, `MAVEN_CENTRAL_PASSWORD`, `SIGNING_KEY`, `SIGNING_PASSWORD`; its `scripts/publish-android.sh`). If its namespace, user token and signing key are set up, steps 1 to 3 are done: reuse the same values here (a token and a key are per account, not per repository). Otherwise:
1. Sign in at https://central.sonatype.com with your GitHub account. Namespaces > add `io.github.chenyilong`; Central shows a verification key: create the public repository it names under your GitHub account, press Verify, then delete the repository.
2. Account > Generate User Token: the two values are `MAVEN_CENTRAL_USERNAME` and `MAVEN_CENTRAL_PASSWORD`.
3. Make a signing key: `gpg --full-generate-key`, `gpg --keyserver keyserver.ubuntu.com --send-keys <id>` (Central checks the public key on a keyserver), `gpg --armor --export-secret-keys <id>` is `SIGNING_KEY`.
4. The first upload uses `publishingType=USER_MANAGED`: the deployment waits in the Portal until you press Publish (`CENTRAL_PUBLISHING_TYPE=AUTOMATIC` changes it after you trust the flow). Source: https://central.sonatype.org/publish/publish-portal-api/.
5. The default group of the Gradle files stays `com.github.ChenYilong` for JitPack; the script passes `-PmavenGroup=io.github.chenyilong` for Central only. The two modules then have different coordinates on JitPack and on Central: after the first release, `docs/Usage-Android.md` should name both.

### npm (React Native, Mini Program)
1. Create an npm account and enable 2FA; add a granular token (packages: read and write) as `NPM_TOKEN`.
2. First release: the package does not exist yet, so a trusted publisher cannot be configured. The workflow publishes with `NPM_TOKEN`.
3. After the first publish, on npmjs.com > the package > Settings > Trusted Publisher: GitHub Actions, user `ChenYilong`, repository `CYLDeallocBlockExecutor`, workflow file `publish-platforms.yml`, environment `release`. Then delete `NPM_TOKEN`. The configuration expires if no publish succeeds within 2 days. Needs npm 11.5.1 or later and Node 22.14 or later (the job uses Node 24), GitHub-hosted runners, and `repository.url` equal to the GitHub repository (the script writes it). Source: https://docs.npmjs.com/trusted-publishers. Do not give `actions/setup-node` a `registry-url`: it sets `NODE_AUTH_TOKEN` and defeats the OIDC login.
4. The scripts publish from a temporary copy: version from the tag, `private` removed, `files` limited (React Native: `src`, `typings`; Mini Program: the runtime files and `typings`; no tests or examples).

### pub.dev (Flutter)
1. Sign in at https://pub.dev with a Google account. Publish the first version by hand: `scripts/publish-platforms.sh flutter <version>` does a dry run, then in the printed staged copy run `dart pub publish`.
2. On the package page > Admin > Automated publishing: enable GitHub Actions, repository `ChenYilong/CYLDeallocBlockExecutor`, tag pattern `{{version}}` (our tags are bare `x.y.z`; pub.dev documents the placeholder, a pattern without a prefix is UNVERIFIED), and require the environment `release`. Source: https://dart.dev/go/automated-publishing. Anyone who can push a matching tag can publish: keep the tag ruleset.
3. The Flutter package is plain Dart (no native code), so the published tarball has no path dependency on the iOS or Android sources.

### HarmonyOS (ohpm)
No CI step: the HAR is built with DevEco Studio and `ohpm publish` asks for the private key's passphrase interactively, and I found no documented way to give it non-interactively. By hand, once per release: register at the OpenHarmony third-party library center, `ssh-keygen -m PEM -t RSA -b 4096` (the passphrase must not be empty), upload the public key in the personal center, `ohpm config set key_path <private key>`, `ohpm config set publish_id <id>`, build the HAR, set its version, `ohpm publish <har>`; a manual review follows. `scripts/publish-platforms.sh harmonyos` prints these steps. UNVERIFIED here: no DevEco or ohpm on this machine.

## Run it

```
bash scripts/publish-platforms.sh <android|react-native|mini-program|flutter|all> <x.y.z>            # dry run, uploads nothing
bash scripts/publish-platforms.sh <platform> <x.y.z> --publish                                         # needs the tag on origin and the secrets
```

Each platform first asks its registry whether the version exists and then does nothing ("already published"), so a repair run of one platform is safe. A missing secret stops with its name, like the `SWIFT_MIRROR_TOKEN` step. `--publish` also requires `scripts/release.sh check-tag` to pass (tag equals `s.version` and exists on origin).

## What was checked (2026-12-06, macOS, JDK 17)

- `npm pack --dry-run` of both npm packages from the staged copies: 11 and 15 files, no tests or examples. `flutter pub publish --dry-run`: 0 warnings, 13 KB.
- Gradle: `:core` and `:binding` publish to the local staging repository with POM metadata (name, license, developer without e-mail, scm), sources and javadoc jars and checksums; the binding's POM depends on `io.github.chenyilong:cyl-dealloc-block-executor-core`.
- JitPack is unchanged: `jitpack.yml`'s install line (`:core:publishToMavenLocal :binding:publishReleasePublicationToMavenLocal`, no `-PmavenGroup`, JDK 17, temporary local repository) built `com.github.ChenYilong:…:1.4.1` POMs, and `:core:test :binding:testDebugUnitTest` passed.
- The bundle leaves out `maven-metadata.xml` (the Portal makes its own); the bundle check is UNVERIFIED against the Portal.
- shellcheck of `scripts/publish-platforms.sh`; with `--publish` and no secrets each platform stops with the secret's name before any upload.
- **UNVERIFIED:** signing (no `gpg` on this machine, none installed on the shared Mac), the upload to the Central Portal, the first npm and pub.dev publishes, the workflow file (never run), pub.dev's prefix-less tag pattern, `dart-lang/setup-dart` creating the pub.dev credentials in a Flutter job, and everything under HarmonyOS.

## Owner decisions

1. The names above (npm package names, Maven group `io.github.chenyilong`). Changing one after the first publish is impossible.
2. The package contents: React Native ships TypeScript source (`src/index.ts`, as the example uses it), not compiled JavaScript.
3. Whether the React Native and Mini Program packages should be published at all before a device check of those ports (they are UNVERIFIED on devices, `Test-Handoff`).
