# Publishing the other platforms

iOS is published by the git tag: the SwiftPM source mirror `CYLDeallocBlockExecutor-Swift` is tagged by `scripts/release.sh tag` and the Release workflow, with the repository secret `SWIFT_MIRROR_TOKEN` (`SPM-Support`, `Release`). This document does the same for the other platforms: one release tag publishes every registry, with `scripts/publish-platforms.sh` and the workflow `docs/todo/20261206/publish-platforms.yml`, removed 2026-12-07: the workflow is `.github/workflows/publish-platforms.yml` on `master` (`e2f00bf`).

**Status (2026-12-07): 1.5.0 is published** on Maven Central (`io.github.chenyilong:cyl-dealloc-block-executor-core` and `-android`), npm (the React Native package, renamed `cyl-dealloc-block-executor-react-native` after 1.5.1, see CHANGELOG.md; and `cyl-dealloc-block-executor-miniprogram`) and pub.dev (`cyl_dealloc_block_executor`, first version by hand); HarmonyOS is by hand and not done. **2026-12-24:** on npm, 1.5.0 and 1.5.1 of the React Native package are under the old name `cyl-dealloc-block-executor`; the new name starts with 1.6.0. 1.5.1 is not on Maven Central (its deployment was VALIDATED and nobody pressed Publish, or it was dropped). **Later on 2026-12-24:** 1.6.0 is on Maven Central, npm and pub.dev. Below, the text written before the first run is kept as it was. Publishing, registering names and creating secrets are the owner's. Registry versions can never be replaced. The scripts are in pull request #62 (branch `feat/platform-publish-master`, based on `master` after #58 to #60 were merged; the older branch `feat/platform-publish` holds the same text on the old base). The version to release is **1.5.0** (`master` has `feat` commits since 1.4.1); the tag also releases iOS.

## What is published where

| Platform | Registry | Package | Secrets |
| --- | --- | --- | --- |
| Android | Maven Central (Central Portal) | `io.github.chenyilong:cyl-dealloc-block-executor-core` and `…-android` | 4, below |
| React Native | npm | `cyl-dealloc-block-executor-react-native` | none after the first publish (OIDC); `NPM_TOKEN` for the first one |
| Mini Program | npm | `cyl-dealloc-block-executor-miniprogram` | same as above |
| Flutter | pub.dev | `cyl_dealloc_block_executor` | none (OIDC); the first version by hand |
| HarmonyOS | OpenHarmony third-party library center (ohpm) | HAR of the module `cyldeallocblockexecutor`, ohpm name `cyl-dealloc-block-executor` | none in CI: by hand (below) |
| iOS | SwiftPM tag and mirror | `CYLDeallocBlockExecutor-Swift` | `SWIFT_MIRROR_TOKEN` (exists) |

"Gradle" users consume the Android package from Maven Central, so no Gradle key is needed: the Gradle Plugin Portal is only for Gradle plugins (keys `gradle.publish.key` and `gradle.publish.secret`), and this library is not one. JitPack keeps working from the tag with no key (`jitpack.yml`, coordinates `com.github.ChenYilong:…`). CocoaPods trunk is read-only since 2026-12-02 (`Release`).

Names checked on 2026-12-06 (free means the registry answered 404): npm `cyl-dealloc-block-executor-miniprogram` and `cyl-dealloc-block-executor-harmonyos` free; pub.dev `cyl_dealloc_block_executor` free; Maven Central path `io/github/chenyilong/` free. Names can be taken by anyone before you register: do it first.

## Secrets to create in GitHub

Put the secrets in the repository (Settings > Secrets and variables > Actions) or in the environment `release`: a job with `environment: release` sees both, so secrets already set at repository level need no change. The environment (Settings > Environments, yourself as required reviewer; GitHub creates it on the first run if it is missing) only adds an approval step before the irreversible uploads. Add a tag ruleset (Settings > Rules) so that only you can create `x.y.z` tags.

| Secret | What | Needed for |
| --- | --- | --- |
| `MAVEN_CENTRAL_USERNAME` | Central Portal user token, username half | Android |
| `MAVEN_CENTRAL_PASSWORD` | Central Portal user token, password half | Android |
| `SIGNING_KEY` | armored private PGP key (`gpg --armor --export-secret-keys <id>`) | Android |
| `SIGNING_PASSWORD` | the key's passphrase | Android |
| `NPM_TOKEN` | npm granular access token, read and write, bypassing 2FA | npm, until a trusted publisher exists |
| `SWIFT_MIRROR_TOKEN` | exists already | iOS mirror |

Nothing else: pub.dev and npm (after the first publish) use GitHub's OIDC token (the jobs have `id-token: write`). JitPack needs no secret.

**The signing pair is required for Maven Central.** Central refuses a deployment in which any file lacks a PGP signature (`.asc`); the user token only says who uploads. Without `SIGNING_KEY` or `SIGNING_PASSWORD` the Android job stops before the upload and names the missing secret. The only ways around it are to skip Maven Central and rely on JitPack, or to create a key inside CI, which Central cannot verify against a keyserver. Look for an existing key before making one (feedback of the CYLTabBarController session, 2026-12-07): the agent Mac has no `gpg`, no `~/.gnupg`, no Gradle properties with a key and no `.asc` or `secring` file, so the key CYLTabBarController used for Maven is not here and an agent will not export a private key into a chat. It is on the computer that published there before (or on the Windows side). On that computer:

- `gpg --list-secret-keys --keyid-format long`: the 16 characters after `sec   rsa4096/` are `<KEY_ID>`; `gpgconf --list-dirs homedir` shows where the keys live (usually `~/.gnupg`).
- `gpg --armor --export-secret-keys <KEY_ID> | pbcopy`, then paste into the GitHub secret `SIGNING_KEY` (do not commit it, do not print it); the key's passphrase is `SIGNING_PASSWORD`.
- `gpg --keyserver hkps://keyserver.ubuntu.com --send-keys <KEY_ID>`: Central verifies the signatures against the public key on a keyserver.
- `gpg --armor --export <KEY_ID> > cyl-public.asc`: the public key as a file, to check a signature later.

CI has no gpg keyring: Gradle signs in memory with the two secrets (`ORG_GRADLE_PROJECT_signingInMemoryKey`, set from `SIGNING_KEY`), and every file of the deployment (aar or jar, pom, sources, javadoc) needs its own `.asc`. If no computer has the key, make a new one once, on your own machine:

1. `gpg --full-generate-key`, and answer its questions like this:
   - **Kind of key: `1` (RSA and RSA).** It is the default. Option `4` (RSA, sign only) also signs for Maven Central and would work, but the default is what Gradle's signing documentation and most Central guides use, and its extra encryption subkey does no harm. Do not choose DSA, ECC or "existing key on a card" (`7` to `14`).
   - **Key size: `4096`.**
   - **Valid for: `2y`** (confirm with `y`). An expired key makes Central reject the next upload, so put a reminder in your calendar and extend it with `gpg --edit-key <key id>`, `expire`, `save`, then upload the public key again. `0` (never expires) also works and removes that chore; for a key whose private half sits in a GitHub secret, `2y` is the safer choice.
   - **Real name and e-mail:** they become public on the keyserver. Use `ChenYilong` and your GitHub no-reply address (`<number>+ChenYilong@users.noreply.github.com`, shown in GitHub Settings > Emails), not a private address. Central does not check the e-mail.
   - **Passphrase:** a strong one, not empty. It is `SIGNING_PASSWORD`.
2. `gpg --list-secret-keys --keyid-format LONG`: note the key id.
3. `gpg --keyserver hkps://keyserver.ubuntu.com --send-keys <key id>`: Central looks the public key up on keyservers.
4. `gpg --armor --export-secret-keys <key id>`: the whole output, with the BEGIN and END lines, is `SIGNING_KEY`.

**Cause found on the owner's Mac (2026-12-07): IPv6.** gpg's keyserver helper (`dirmngr`) tried the server's IPv6 address first and the Mac has no IPv6 route, which gives "No route to host". Fix, once:

1. `echo "disable-ipv6" >> ~/.gnupg/dirmngr.conf`
2. `gpgconf --kill dirmngr` (it restarts by itself on the next gpg command)
3. `gpg --keyserver hkps://keyserver.ubuntu.com --send-keys <key id>` again.

gpg can still report a silent failure after that. Then upload the exported public key in the browser (option 2 below) and check it (option 4); the lookup `https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x<key id>` returned HTTP 200 for the owner's key. To undo the fix, remove the `disable-ipv6` line from `~/.gnupg/dirmngr.conf` and run `gpgconf --kill dirmngr`. The CYLTabBarController session logged the same case as section 29 of its document.

If it is not IPv6, the other usual reason is that plain `--keyserver keyserver.ubuntu.com` talks to the HKP port 11371, which many networks, company firewalls and proxies block; the server itself is fine (checked 2026-12-07 from the agent Mac: HTTPS 200, ports 11371 and 443 open). Try in this order:

1. Use HTTPS, port 443: `gpg --keyserver hkps://keyserver.ubuntu.com --send-keys <key id>` (the commands above already say `hkps://`). Behind a proxy add `--keyserver-options http-proxy=http://<host>:<port>`.
2. Upload in the browser, which needs no gpg network access: `gpg --armor --export <key id>`, copy the whole output, and paste it at https://keyserver.ubuntu.com/#submitKey. Do the same at https://keys.openpgp.org/upload if you want a second keyserver (the page then offers to verify your e-mail; searching by fingerprint works without it).
3. Another network: a phone hotspot or a VPN, then step 1 again.
4. Check that the key is public: open `https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x<key id>` in a browser; it must show a `BEGIN PGP PUBLIC KEY BLOCK`. Or `gpg --keyserver hkps://keyserver.ubuntu.com --recv-keys <key id>` on another computer. A new key can need a few minutes to appear.

CYLTabBarController uses the same four Maven secret names under the same group (its `docs/Android-Library.md` repeats these steps): reuse its key and token. A GitHub secret can only be written, never read back, so the key has to be exported again from the computer that holds it.

## Registration, per platform

### Maven Central (Android)
The sibling repository CYLTabBarController already publishes to Maven Central under `io.github.chenyilong` with the same secret names (`MAVEN_CENTRAL_USERNAME`, `MAVEN_CENTRAL_PASSWORD`, `SIGNING_KEY`, `SIGNING_PASSWORD`; its `scripts/publish-android.sh`). If its namespace, user token and signing key are set up, steps 1 to 3 are done: reuse the same values here (a token and a key are per account, not per repository). Otherwise:
1. Sign in at https://central.sonatype.com with your GitHub account. Namespaces > add `io.github.chenyilong`; Central shows a verification key: create the public repository it names under your GitHub account, press Verify, then delete the repository.
2. Account > Generate User Token: the two values are `MAVEN_CENTRAL_USERNAME` and `MAVEN_CENTRAL_PASSWORD`.
3. Make a signing key: `gpg --full-generate-key`, `gpg --keyserver hkps://keyserver.ubuntu.com --send-keys <id>` (Central checks the public key on a keyserver), `gpg --armor --export-secret-keys <id>` is `SIGNING_KEY`.
4. The first upload uses `publishingType=USER_MANAGED`: the deployment waits in the Portal until you press Publish (`CENTRAL_PUBLISHING_TYPE=AUTOMATIC` changes it after you trust the flow). Source: https://central.sonatype.org/publish/publish-portal-api/.
5. The default group of the Gradle files stays `com.github.ChenYilong` for JitPack; the script passes `-PmavenGroup=io.github.chenyilong` for Central only. The two modules then have different coordinates on JitPack and on Central: after the first release, `docs/Usage-Android.md` should name both.

### npm (React Native, Mini Program)
1. Create an npm account and enable 2FA, then make the token `NPM_TOKEN` (step by step below).

   **Why the first run failed:** `E403 Forbidden - PUT https://registry.npmjs.org/<name>` means npm accepted the token but it may not publish. The usual reasons: the secret is empty or has a typo, the token is expired, it is read-only, it is limited to packages that already exist (a new package does not exist yet, so a token limited to selected packages cannot create it), or it does not bypass 2FA (a CI job cannot type a one-time code).

   **Make the token (about 3 minutes):**
   1. Sign in at https://www.npmjs.com/ (create the account first if there is none and confirm the e-mail). Account menu > Account > Two-Factor Authentication: turn it on (authorization and publishing).
   2. Account menu > **Access Tokens** > **Generate New Token** > **Granular Access Token**.
   3. Fill the form:
      - Token name: `cyl-dealloc-publish` (any name).
      - Expiration: 30 or 90 days (the longest npm allows for a token that bypasses 2FA is 90 days; put the end date in your calendar). The token is needed only for the first publish of each package, so a short one is fine.
      - **Allow bypass two-factor authentication** (or **Bypass 2FA**): tick it. Without it the publish stops at the one-time-code step.
      - **Packages and scopes** > Permissions: **Read and write**.
      - **Select packages**: choose **All packages** (not "Only select packages": the two packages do not exist yet, so they cannot be selected).
      - Organizations: leave it at no access.
   4. **Generate Token**. The value (starts with `npm_`) is shown once: copy it now.
   5. GitHub: repository Settings > Secrets and variables > Actions > `NPM_TOKEN` > Update (or New repository secret). Paste, with no spaces, quotes or line break around it, and save.
   6. Check it on your own computer before running the workflow: `NPM_TOKEN=npm_xxx; npm whoami --registry https://registry.npmjs.org --//registry.npmjs.org/:_authToken=$NPM_TOKEN` prints your user name when the token is valid.
   7. GitHub: Actions > **Publish platforms** > the run of tag `1.5.0` > **Re-run failed jobs** (or Run workflow with tag `1.5.0`). Both npm jobs should now print `+ <name>@1.5.0`; a platform that already has the version prints "already published" and is skipped.

   **If it still says E403:** the package name may be taken by somebody else (open `https://www.npmjs.com/package/cyl-dealloc-block-executor-react-native` and `…-miniprogram`: a 404 page means free); a scoped name like `@chenyilong/…` is the safe alternative (set `NPM_NAME_REACT_NATIVE` and `NPM_NAME_MINI_PROGRAM`, and use `--access public`, which the script passes). If npm shows a notice that tokens bypassing 2FA are being restricted for direct publishing (it did in the first run), use the trusted publisher of step 3 for later versions; the first version still needs the token.
2. First release: the package does not exist yet, so a trusted publisher cannot be configured. The workflow publishes with `NPM_TOKEN`.
3. After the first publish, on npmjs.com > the package > Settings > Trusted Publisher: GitHub Actions, user `ChenYilong`, repository `CYLDeallocBlockExecutor`, workflow file `publish-platforms.yml`, environment `release`. Then delete `NPM_TOKEN`. The configuration expires if no publish succeeds within 2 days. Needs npm 11.5.1 or later and Node 22.14 or later (the job uses Node 24), GitHub-hosted runners, and `repository.url` equal to the GitHub repository (the script writes it). Source: https://docs.npmjs.com/trusted-publishers. Do not give `actions/setup-node` a `registry-url`: it sets `NODE_AUTH_TOKEN` and defeats the OIDC login.
4. The scripts publish from a temporary copy: version from the tag, `private` removed, `files` limited (React Native: `src`, `typings`; Mini Program: the runtime files and `typings`; no tests or examples).

### pub.dev (Flutter)
1. Sign in at https://pub.dev with a Google account. Publish the first version by hand: `scripts/publish-platforms.sh flutter <version>` does a dry run, then in the printed staged copy run `dart pub publish`.
2. On the package page > Admin > Automated publishing: enable GitHub Actions, repository `ChenYilong/CYLDeallocBlockExecutor`, tag pattern `{{version}}` (our tags are bare `x.y.z`; pub.dev documents the placeholder, a pattern without a prefix is UNVERIFIED), and "require environment" left off (owner's choice, done 2026-12-07); then set the repository variable `PUB_DEV_ENABLED=true` (set 2026-12-07), which switches on the job `pub-dev`. Only a tag push can publish (not `workflow_dispatch`). Source: https://dart.dev/go/automated-publishing. Anyone who can push a matching tag can publish: keep the tag ruleset.
3. The Flutter package is plain Dart (no native code), so the published tarball has no path dependency on the iOS or Android sources.

### HarmonyOS (ohpm)
No CI step: the HAR is built with DevEco Studio and `ohpm publish` asks for the private key's passphrase interactively, and I found no documented way to give it non-interactively. By hand, once per release: register at the OpenHarmony third-party library center, `ssh-keygen -m PEM -t RSA -b 4096` (the passphrase must not be empty), upload the public key in the personal center, `ohpm config set key_path <private key>`, `ohpm config set publish_id <id>`, check that `HarmonyOS/cyldeallocblockexecutor/oh-package.json5` has the version of the tag (`scripts/release.sh bump` sets it), then build the HAR (the version is fixed when the HAR is built) and run `ohpm publish <har>`; a manual review follows. `scripts/publish-platforms.sh harmonyos <x.y.z>` prints the steps. UNVERIFIED here: no DevEco or ohpm on this machine.

## Release order

1. **Add the workflow.** Done: `.github/workflows/publish-platforms.yml` is on `master` (`e2f00bf`, same file name: npm and pub.dev name it). A tag push runs the workflow file of the tagged commit, so it must be in the commit that is tagged. With a `workflow`-scoped `gh` login an agent session pushes workflow files itself (`docs/instructions/ci-cd.md`, "Release setup on this machine"); the copy in `docs/todo/20261206/` was removed on 2026-12-07.
2. **Secrets and registrations** as above. Maven needs all four secrets; npm needs `NPM_TOKEN` for the first publish.
3. **CI green** on the head of pull request #62 (the head changes when the workflow is added).
4. **Merge** pull request #62, then `sh scripts/release.sh tag 1.5.0`: it tags the main repository and the Swift mirror, and the tag push starts `release.yml` (iOS) and `publish-platforms.yml` (the other platforms, behind the `release` approval).
5. **Read the run.** Maven Central: the deployment waits in the Portal (`USER_MANAGED`); press Publish after it shows VALIDATED. Until then `repo1.maven.org` has nothing. npm: when the first publish worked, configure the trusted publisher and delete `NPM_TOKEN`. pub.dev: publish the first version by hand before the workflow can. HarmonyOS: by hand.
6. **A failed platform** is repaired in Actions > Publish platforms with the same tag; platforms that already have the version print "already published" and are skipped. npm: **Run workflow** or **Re-run failed jobs**. pub.dev: only **Re-run failed jobs** of the run that the tag push started. Android: first look in the Central Portal; if a deployment of this version is VALIDATED, press **Publish** and do not run again, because the script asks only repo1.maven.org.
7. **Afterwards**: `docs/Usage-Android.md` should name both coordinates (JitPack `com.github.ChenYilong:…` and Central `io.github.chenyilong:…`), and the usage documents of the other platforms get their install lines.

## Run it

```
bash scripts/publish-platforms.sh <android|react-native|mini-program|flutter|all> <x.y.z>            # dry run, uploads nothing
bash scripts/publish-platforms.sh <platform> <x.y.z> --publish                                         # needs the tag on origin and the secrets
```

Each platform first asks its registry whether the version exists and then does nothing ("already published"), so a repair run of one platform is safe for npm and pub.dev; for Android, look in the Central Portal first (step 6). A missing secret stops with its name, like the `SWIFT_MIRROR_TOKEN` step. `--publish` also requires `scripts/release.sh check-tag` to pass (tag equals `s.version` and exists on origin).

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
3. Default, unless you overrule it: the React Native and Mini Program packages are published without a device check of those ports (they are UNVERIFIED on devices, `Test-Handoff`); the tag, the merge and the `release` approval are the gate.
4. The version number 1.5.0.
