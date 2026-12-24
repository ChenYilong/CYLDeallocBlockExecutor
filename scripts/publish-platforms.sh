#!/bin/bash
# Publishes the platform packages of one release tag (iOS is the SwiftPM tag and its mirror: scripts/release.sh).
#
#   scripts/publish-platforms.sh <platform> <x.y.z> [--publish]
#   platform: android | react-native | mini-program | flutter | all | harmonyos (prints the manual steps)
#
# Without --publish nothing is uploaded: the package is built in a temporary copy and checked (a dry run). With --publish the
# upload runs, and a missing credential stops with the name of the secret and the command to run by hand, like the SwiftPM
# mirror step (SWIFT_MIRROR_TOKEN). Versions on these registries can never be replaced, so every platform first asks its
# registry whether the version is already there and then does nothing: a repair run of one platform is safe for npm and
# pub.dev. Not so for Android: Maven Central answers only after Publish was pressed in the Central Portal, and a deployment
# that still waits there is not seen, so a second run uploads another one. Look in the Portal before repeating it.
# Secrets (docs/Publishing-Platforms.md):
#   android       MAVEN_CENTRAL_USERNAME, MAVEN_CENTRAL_PASSWORD (Central Portal user token), SIGNING_KEY, SIGNING_PASSWORD
#   npm           none with a trusted publisher (GitHub OIDC); NPM_TOKEN until the package exists (first publish) or as a fallback
#   flutter       none (pub.dev OIDC; the first version is published by hand)
# The tracked directories are never edited: each package is staged in a temporary copy (version from the tag, "private" and
# "publish_to: none" removed). Nothing here tags, merges or changes a registry setting.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
PLATFORM="${1:-}"; VERSION="${2:-}"; MODE="${3:-dry-run}"
REPO_URL="https://github.com/ChenYilong/CYLDeallocBlockExecutor"
MAVEN_GROUP="${MAVEN_GROUP:-io.github.chenyilong}"
NPM_RN="${NPM_NAME_REACT_NATIVE:-cyl-dealloc-block-executor-react-native}"
NPM_MP="${NPM_NAME_MINI_PROGRAM:-cyl-dealloc-block-executor-miniprogram}"
PUB_NAME="cyl_dealloc_block_executor"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/cyl-publish.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

usage() { sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
[[ -n "$PLATFORM" ]] || usage
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || usage
case "$MODE" in dry-run|--publish) ;; *) usage ;; esac
PUBLISH=false; [[ "$MODE" = "--publish" ]] && PUBLISH=true

# The tag is the release: it must equal s.version and, for an upload, exist on origin (the same gate as the Release workflow).
if $PUBLISH; then
  sh scripts/release.sh check-tag "$VERSION"
else
  [[ "$(sh scripts/release.sh version)" = "$VERSION" ]] || { echo "error: $VERSION is not s.version ($(sh scripts/release.sh version))" >&2; exit 1; }
fi

need_secret() { # name, how to run by hand
  local name=$1
  eval "value=\${$name:-}"
  if [[ -z "$value" ]]; then
    echo "error: the repository secret $name is not set. Run by hand: $2" >&2
    exit 1
  fi
}

# --- npm (React Native, Mini Program) ---------------------------------------------------------------------------------
stage_npm() { # dir, name, files...  -> $WORK/npm-<name>
  local dir="$1" name="$2"; shift 2
  # Called in $( ), where bash turns errexit off: without this a failed copy still ends with status 0.
  set -e
  local out="$WORK/npm-$name"
  mkdir -p "$out"
  for f in "$@"; do
    [[ -e "$ROOT/$dir/$f" ]] || { echo "error: missing from the package: $f (no $dir/$f)" >&2; exit 1; }
    cp -R "$ROOT/$dir/$f" "$out/"
  done
  cp "$ROOT/LICENSE" "$out/LICENSE"
  node - "$ROOT/$dir/package.json" "$out/package.json" "$name" "$VERSION" "$dir" "$REPO_URL" "$@" <<'JS'
const fs = require('fs');
const [src, dst, name, version, dir, repo, ...files] = process.argv.slice(2);
const p = JSON.parse(fs.readFileSync(src, 'utf8'));
delete p.private; delete p.scripts; delete p.devDependencies;
Object.assign(p, {
  name, version, license: 'SEE LICENSE IN LICENSE', files: [...files, 'LICENSE'],
  repository: { type: 'git', url: `git+${repo}.git`, directory: dir },   // must equal the GitHub repository (trusted publishing)
  homepage: repo, bugs: { url: `${repo}/issues` },
  publishConfig: { access: 'public' },
});
fs.writeFileSync(dst, JSON.stringify(p, null, 2) + '\n');
JS
  # The README of a package is the usage document of its platform.
  case "$dir" in
    ReactNative) cp "$ROOT/docs/Usage-ReactNative.md" "$out/README.md" ;;
    MiniProgram) cp "$ROOT/docs/Usage-MiniProgram.md" "$out/README.md" ;;
    *) ;;
  esac
  for f in "$@"; do
    [[ -e "$out/$f" ]] || { echo "error: missing from the package: $f" >&2; return 1; }
  done
  echo "$out"
}

publish_npm() { # dir, name, files...
  local dir="$1" name="$2"; shift 2
  echo "== npm $name@$VERSION"
  if npm view "$name@$VERSION" version > /dev/null 2>&1; then echo "already published: $name@$VERSION"; return 0; fi
  local out; out="$(stage_npm "$dir" "$name" "$@")"
  (cd "$out" && npm pack --dry-run 2>&1 | tail -n +1)
  # The files list is fixed by hand: unpack the real tarball and check that every relative import of it resolves inside it.
  (cd "$out" && npm pack --pack-destination "$WORK" > /dev/null) && mkdir -p "$WORK/unpacked-$name" && tar -xzf "$WORK/$name-$VERSION.tgz" -C "$WORK/unpacked-$name"
  node - "$WORK/unpacked-$name/package" << 'JS'
const fs = require('fs'), path = require('path');
const root = process.argv[2]; let missing = 0, checked = 0;
const walk = (d) => fs.readdirSync(d, { withFileTypes: true }).flatMap((e) => e.isDirectory() ? walk(path.join(d, e.name)) : [path.join(d, e.name)]);
for (const f of walk(root).filter((f) => /\.(js|ts)$/.test(f) && !f.endsWith('.d.ts'))) {
  const text = fs.readFileSync(f, 'utf8').split('\n').filter((l) => !/^\s*(\/\/|\*|\/\*)/.test(l)).join('\n');   // comments may name files
  for (const m of text.matchAll(/(?:from\s+|require\()\s*['"](\.{1,2}\/[^'"]+)['"]/g)) {
    checked++;
    const base = path.resolve(path.dirname(f), m[1]);
    const ok = ['', '.js', '.ts', '.json', '/index.js', '/index.ts'].some((x) => fs.existsSync(base + x) && fs.statSync(base + x).isFile());
    if (!ok) { missing++; console.error(`missing in the package: ${m[1]} (imported by ${path.relative(root, f)})`); }
  }
}
console.log(`relative imports checked: ${checked}, missing: ${missing}`);
process.exit(missing ? 1 : 0);
JS
  $PUBLISH || { echo "dry run: nothing uploaded"; return 0; }
  if [[ -n "${NODE_AUTH_TOKEN:-${NPM_TOKEN:-}}" ]]; then
    # A token (the first publish, or a fallback). Written to a temporary npmrc, never to the repository.
    printf '//registry.npmjs.org/:_authToken=%s\n' "${NODE_AUTH_TOKEN:-$NPM_TOKEN}" > "$WORK/npmrc"
    (cd "$out" && npm publish --userconfig "$WORK/npmrc" --access public)
  elif [[ -n "${ACTIONS_ID_TOKEN_REQUEST_URL:-}" ]]; then
    # GitHub OIDC (npm trusted publishing): needs the permission id-token: write, npm 11.5.1 or later, and NO registry-url in setup-node.
    (cd "$out" && npm publish --access public)
  else
    need_secret NPM_TOKEN "cd <staged dir> && npm publish --access public   (first publish; see docs/Publishing-Platforms.md)"
  fi
}

# --- Flutter (pub.dev) --------------------------------------------------------------------------------------------------
publish_flutter() {
  echo "== pub.dev $PUB_NAME@$VERSION"
  # Not `curl | grep -q`: under pipefail, curl's SIGPIPE after an early grep match would read as "not published" (SC2337).
  if grep -q "\"version\":\"$VERSION\"" < <(curl -fsS "https://pub.dev/api/packages/$PUB_NAME" 2> /dev/null); then
    echo "already published: $PUB_NAME@$VERSION"; return 0
  fi
  local out="$WORK/flutter"; mkdir -p "$out"
  (cd "$ROOT/Flutter" && cp -R lib pubspec.yaml analysis_options.yaml "$out/")
  cp "$ROOT/LICENSE" "$out/LICENSE"
  cp "$ROOT/docs/Usage-Flutter.md" "$out/README.md"
  printf '## %s\n\n- Release %s of CYLDeallocBlockExecutor, see %s/releases/tag/%s.\n' "$VERSION" "$VERSION" "$REPO_URL" "$VERSION" > "$out/CHANGELOG.md"
  sed -i.bak -e '/^publish_to:/d' -e "s/^version: .*/version: $VERSION/" "$out/pubspec.yaml" && rm "$out/pubspec.yaml.bak"
  printf 'homepage: %s\nrepository: %s\n' "$REPO_URL" "$REPO_URL" >> "$out/pubspec.yaml"
  (cd "$out" && flutter pub get > /dev/null && flutter pub publish --dry-run)
  $PUBLISH || { echo "dry run: nothing uploaded"; return 0; }
  # pub.dev accepts only a package that exists already (the first version is published by hand) and a GitHub OIDC token.
  [[ -n "${ACTIONS_ID_TOKEN_REQUEST_URL:-}" ]] || { echo "error: pub.dev publishing needs the GitHub OIDC token (workflow with id-token: write). By hand: cd <staged dir> && dart pub publish" >&2; exit 1; }
  (cd "$out" && dart pub publish --force)
}

# --- Android (Maven Central through the Central Portal) -------------------------------------------------------------------
publish_android() {
  echo "== Maven Central $MAVEN_GROUP:cyl-dealloc-block-executor-{core,android}:$VERSION"
  local path="${MAVEN_GROUP//./\/}/cyl-dealloc-block-executor-core/$VERSION/cyl-dealloc-block-executor-core-$VERSION.pom"
  if [[ "$(curl -s -o /dev/null -w '%{http_code}' -I "https://repo1.maven.org/maven2/$path")" = "200" ]]; then
    echo "already published: $MAVEN_GROUP $VERSION"; return 0
  fi
  if $PUBLISH; then
    need_secret MAVEN_CENTRAL_USERNAME "see docs/Publishing-Platforms.md (Maven Central)"
    need_secret MAVEN_CENTRAL_PASSWORD "see docs/Publishing-Platforms.md (Maven Central)"
    need_secret SIGNING_KEY "see docs/Publishing-Platforms.md (signing key)"
    need_secret SIGNING_PASSWORD "see docs/Publishing-Platforms.md (signing key)"
    # Gradle reads these exact property names (ORG_GRADLE_PROJECT_<property>), so they cannot be ALL_CAPS.
    export ORG_GRADLE_PROJECT_signingInMemoryKey="$SIGNING_KEY" ORG_GRADLE_PROJECT_signingInMemoryKeyPassword="$SIGNING_PASSWORD" # NOSONAR
  fi
  rm -rf Android/build/central-staging
  (cd Android && VERSION="$VERSION" ./gradlew --console=plain -PmavenGroup="$MAVEN_GROUP" \
    :core:publishAllPublicationsToStagingRepository :binding:publishAllPublicationsToStagingRepository)
  local staging="$ROOT/Android/build/central-staging" bundle="$WORK/central-bundle.zip"
  # Without maven-metadata.xml: the Central Portal makes its own (the same as CYLTabBarController's scripts/publish-android.sh).
  find "$staging" -type f -name 'maven-metadata.xml*' -delete
  # Git Bash on Windows has no zip: the JDK that Gradle just used has jar (M: no manifest, so the same content).
  if command -v zip > /dev/null 2>&1; then
    (cd "$staging" && zip -q -r "$bundle" .)
  elif [[ -n "${JAVA_HOME:-}" && -x "$JAVA_HOME/bin/jar" ]]; then
    "$JAVA_HOME/bin/jar" cMf "$bundle" -C "$staging" .
  else
    echo "error: neither zip nor \$JAVA_HOME/bin/jar found: cannot make the Central bundle" >&2; exit 1
  fi
  echo "bundle: $(find "$staging" -type f | wc -l | tr -d ' ') files"
  $PUBLISH || { echo "dry run: nothing uploaded (unsigned bundle; Central refuses it without .asc files)"; return 0; }
  # https://central.sonatype.org/publish/publish-portal-api/: Bearer base64(username:password); USER_MANAGED keeps the deployment in the Portal until a person presses Publish.
  local auth deployment
  auth="$(printf '%s:%s' "$MAVEN_CENTRAL_USERNAME" "$MAVEN_CENTRAL_PASSWORD" | base64 | tr -d '\n')"
  deployment="$(curl -fsS --request POST --header "Authorization: Bearer $auth" \
    --form "bundle=@$bundle" "https://central.sonatype.com/api/v1/publisher/upload?name=CYLDeallocBlockExecutor-$VERSION&publishingType=${CENTRAL_PUBLISHING_TYPE:-USER_MANAGED}")"
  echo "Central Portal deployment id: $deployment"
  for _ in $(seq 1 30); do
    state="$(curl -fsS --request POST --header "Authorization: Bearer $auth" "https://central.sonatype.com/api/v1/publisher/status?id=$deployment")"
    echo "$state" | grep -o '"deploymentState":"[A-Z_]*"' || true
    case "$state" in *'"FAILED"'*) echo "$state" >&2; exit 1 ;; *'"VALIDATED"'*|*'"PUBLISHING"'*|*'"PUBLISHED"'*) break ;; *) ;; esac
    sleep 10
  done
}

harmonyos() {
  cat << 'T'
HarmonyOS (ohpm) is published by hand from a machine with DevEco Studio; there is no non-interactive path for the key passphrase.
  1. Check that the version in HarmonyOS/cyldeallocblockexecutor/oh-package.json5 is the tag (scripts/release.sh bump sets it); it is fixed when the HAR is built.
  2. cd HarmonyOS && hvigor/DevEco: build the HAR of the module `cyldeallocblockexecutor` (its ohpm name is `cyl-dealloc-block-executor`) (Build > Build Hap(s)/APP(s) > Build HAR(s)).
  3. ohpm publish <path>/cyldeallocblockexecutor.har   (needs ohpm config key_path and publish_id; see docs/Publishing-Platforms.md)
T
}

case "$PLATFORM" in
  android)       publish_android ;;
  react-native)  publish_npm ReactNative "$NPM_RN" src typings ;;
  mini-program)  publish_npm MiniProgram "$NPM_MP" index.js center.js controller.js log.js registry.js types.js weak.js webpage.js typings ;;
  flutter)       publish_flutter ;;
  harmonyos)     harmonyos ;;
  all)           failed=""
                 for p in android react-native mini-program flutter; do bash "$0" "$p" "$VERSION" "$MODE" || failed="$failed $p"; done
                 [[ -z "$failed" ]] || { echo "FAILED:$failed" >&2; exit 1; } ;;
  *) usage ;;
esac
