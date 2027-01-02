#!/usr/bin/env bash
# Tests of the guard, local CI and publish (dry run only) scripts, with stub tools. Nothing is built, uploaded or tagged.
# Usage: bash Tests/test-local-ci-scripts.sh
# shellcheck disable=SC2016  # the single-quoted stub bodies expand in the stub, on purpose
set -uo pipefail
[[ -z "${CYL_SCRIPT_TEST:-}" ]] || { echo "test-local-ci-scripts: skipped inside its own run"; exit 0; }
export CYL_SCRIPT_TEST=1
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/cyl-scripts.XXXXXX")"
trap 'rm -rf "$work"' EXIT
failed=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1" >&2; failed=1; }
has() { if grep -qF -- "$2" "$1"; then ok "$3"; else bad "$3 (no '$2')"; fi; }
stub() { # name, body
  printf '#!/bin/sh\n%s\n' "$2" > "$work/bin/$1"
  chmod +x "$work/bin/$1"
}
copy_repo() { # destination: a git repository with the tracked files as they are in the working tree
  mkdir -p "$1"
  (cd "$ROOT" && git ls-files -z | COPYFILE_DISABLE=1 xargs -0 tar -cf -) | tar -xf - -C "$1"
  (cd "$1" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm t)
}

# ci.yml: a documents-only head skips the shellcheck job, so `changes` runs the guards that read documents.
changes_job="$(awk '/^  changes:/{f=1;next} /^  [a-z]/{f=0} f' "$ROOT/.github/workflows/ci.yml")"
for guard in test-release-bump check-spm-podspec-parity check-doc-links; do
  step="$(printf '%s\n' "$changes_job" | grep -B3 -F "run: bash Tests/$guard.sh" || true)"
  if [[ "$step" == *"if: steps.decide.outputs.code == 'false'"* ]]; then ok "changes job runs $guard when code is skipped"
  else bad "changes job does not run $guard when code is skipped"; fi
done

# parity: the plugin version equals s.version.
copy_repo "$work/parity"
sed 's/\("version"[[:space:]]*:[[:space:]]*"\)[^"]*"/\10.0.1"/' "$work/parity/.claude-plugin/plugin.json" > "$work/p.json"
cp "$work/p.json" "$work/parity/.claude-plugin/plugin.json"
if bash "$work/parity/Tests/check-spm-podspec-parity.sh" > "$work/parity.log" 2>&1; then bad "parity accepts an old plugin version"
else has "$work/parity.log" "plugin" "parity rejects an old plugin version"; fi

# retry and net_check, taken from run-local-ci.sh; sleep only records its argument.
fns="$work/fns.sh"
sed -n '/^retry() {/,/^}/p;/^net_check() {/,/^}/p' "$ROOT/Tests/run-local-ci.sh" > "$fns"
probe() { # command...: runs it with the functions; prints "<exit> <attempts> <seconds slept>"
  : > "$work/slept"; : > "$work/tries"
  # shellcheck disable=SC2016  # expanded by the child shell
  bash -c 'w=$0; . "$w/fns.sh"; sleep() { echo "$1" >> "$w/slept"; }; curl() { echo c >> "$w/tries"; return 6; }
    fail_with() { echo x >> "$w/tries"; return "$1"; }; "$@"' "$work" "$@" > /dev/null 2>&1
  local rc=$?
  echo "$rc $(wc -l < "$work/tries" | tr -d ' ') $(awk '{s+=$1} END {print s+0}' "$work/slept")"
}
for code in 65 126 127; do
  got="$(probe retry 4 fail_with "$code")"
  if [[ "$got" == "$code 1 0" ]]; then ok "retry returns at once for exit $code"; else bad "retry for exit $code: $got"; fi
done
got="$(probe retry 4 fail_with 74)"
if [[ "$got" == "74 4 90" ]]; then ok "retry repeats a network exit"; else bad "retry for exit 74: $got"; fi
read -r rc tries slept <<< "$(probe net_check unreachable.invalid)"
if [[ "$rc" == 75 && "$tries" -ge 2 && "$slept" -le 15 ]]; then ok "net_check fails fast ($tries tries, ${slept} s)"; else bad "net_check: exit $rc, $tries tries, ${slept} s of pauses"; fi

# run-local-ci.sh with tools that fail: every job prints an exit= line and the script fails. CYL_BASE_REF names no branch, so the
# merge-conflict check cannot run, whatever `origin` is here (in local CI it is another clone, whose master can be old).
mkdir -p "$work/bin" "$work/home" "$work/tmp"
for tool in shellcheck carthage xcodebuild swift python3; do stub "$tool" 'exit 1'; done
for tool in sw_vers node curl sleep; do stub "$tool" 'exit 0'; done
stub xcrun 'case "$2" in create) exit 1 ;; *) exit 0 ;; esac'
HOME="$work/home" TMPDIR="$work/tmp" FLUTTER='' CYL_RESOLVE_TIMEOUT=5 CYL_BASE_REF=no-such-branch PATH="$work/bin:$PATH" bash "$ROOT/Tests/run-local-ci.sh" > "$work/ci.log" 2>&1
rc=$?
if [[ $rc -ne 0 ]]; then ok "run-local-ci exits non-zero when jobs fail"; else bad "run-local-ci exits 0 when jobs fail"; fi
for name in merge-conflicts remote lifecycle-debug lifecycle-release android flutter flutter-ios lint-dart; do
  has "$work/ci.log" "$name exit=127" "a job that did not start prints exit=127: $name"
done
if grep -qw spm < <(grep -E '^failed:' "$work/ci.log" | grep -w shellcheck); then ok "run-local-ci names the failed jobs"; else bad "run-local-ci does not name shellcheck and spm as failed"; fi
if grep -Eq '^total: [0-9]+ passed, [0-9]+ failed, [0-9]+ not started' "$work/ci.log"; then ok "run-local-ci prints a total"; else bad "run-local-ci prints no total"; fi

rm -f "$work/bin/sleep"   # the watchdog of the next script needs the real one
# The remote consumer's clone uses HTTP/1.1 (CI and local CI both run this script).
stub xcodebuild 'git config --get http.version >> "$CYL_HTTP_LOG"; exit 1'
CYL_HTTP_LOG="$work/http.log" TMPDIR="$work/tmp" CYL_RESOLVE_TIMEOUT=5 PATH="$work/bin:$PATH" \
  bash "$ROOT/Tests/check-spm-remote-consumer.sh" 0000000000000000000000000000000000000000 > /dev/null 2>&1
has "$work/http.log" "HTTP/1.1" "the remote consumer resolves over HTTP/1.1"

# publish dry run: a file of the package list that is missing fails the run (never a publish: no --publish here).
copy_repo "$work/publish"
rm -rf "$work/publish/MiniProgram/typings"
stub npm 'case "$1" in view) exit 1 ;; publish) exit 99 ;; *) exit 0 ;; esac'
version="$(cd "$work/publish" && sh scripts/release.sh version)"
TMPDIR="$work/tmp" PATH="$work/bin:$PATH" bash "$work/publish/scripts/publish-platforms.sh" mini-program "$version" > "$work/publish.log" 2>&1
rc=$?
if [[ $rc -ne 0 ]] && grep -qF 'missing from the package: typings' "$work/publish.log"; then ok "publish dry run stops at a missing file"
else bad "publish dry run does not report MiniProgram/typings as missing (exit $rc)"; fi

# A copy that fails inside the staging function (the README) stops the run before anything is packed.
copy_repo "$work/readme"
rm -f "$work/readme/docs/Usage-MiniProgram.md"
stub npm 'echo "$1" >> "$CYL_NPM_LOG"; case "$1" in view) exit 1 ;; publish) exit 99 ;; *) exit 0 ;; esac'
CYL_NPM_LOG="$work/npm.log" TMPDIR="$work/tmp" PATH="$work/bin:$PATH" bash "$work/readme/scripts/publish-platforms.sh" mini-program "$version" > "$work/readme.log" 2>&1
rc=$?
if [[ $rc -ne 0 ]] && ! grep -qx pack "$work/npm.log"; then ok "publish dry run stops when the README cannot be copied"
else bad "publish dry run packs without the README (exit $rc)"; fi

# free-ram-macos.sh --help prints its header comment and no code.
bash "$ROOT/scripts/Free-RAM.sh" --help > "$work/help.log" 2>&1
has "$work/help.log" "--reset-lock" "free-ram --help lists the options"
if grep -qE '^(set -u|HERE=|DRY_RUN=)' "$work/help.log"; then bad "free-ram --help prints code lines"
else ok "free-ram --help prints no code lines"; fi

# check-doc-links.sh: the task log has no broken relative link, and a broken one is reported by name.
if bash "$ROOT/Tests/check-doc-links.sh"; then ok "the task log has no broken relative link"; else bad "the task log has a broken link"; fi
printf '[a](here.md) [b](here.md#part) [c](https://example.invalid/x)\n' > "$work/links.md"
: > "$work/here.md"
if bash "$ROOT/Tests/check-doc-links.sh" "$work/links.md"; then ok "good links pass"; else bad "good links are reported"; fi
printf '[d](gone.md)\n' >> "$work/links.md"
if bash "$ROOT/Tests/check-doc-links.sh" "$work/links.md" 2> "$work/links.log"; then bad "a broken link passes"
else has "$work/links.log" "gone.md" "a broken link is named"; fi

# install-flutter.sh: on each runner platform, an archive with another digest is rejected before it is unpacked; the right
# one is unpacked and on PATH.
mkdir -p "$work/bin" "$work/sdk/flutter/bin"
printf '#!/bin/sh\n' > "$work/sdk/flutter/bin/flutter"
chmod +x "$work/sdk/flutter/bin/flutter"
COPYFILE_DISABLE=1 tar -cJf "$work/flutter.tar.xz" -C "$work/sdk" flutter
(cd "$work/sdk" && zip -qr "$work/flutter.zip" flutter)
rm -f "$work/bin/node"   # the script reads lint/profile.json with the real node
stub curl 'while [ "$1" != -o ]; do shift; done; cp "$CYL_ARCHIVE" "$2"'
stub uname 'case "$1" in -s) echo "${CYL_PLATFORM%-*}" ;; -m) echo "${CYL_PLATFORM#*-}" ;; esac'
for case in Linux-x86_64:flutter.tar.xz:flutterLinuxSha256 Darwin-arm64:flutter.zip:flutterMacosArm64Sha256; do
  IFS=: read -r platform file key <<< "$case"
  copy_repo "$work/flutter-$platform"
  install() { # target folder, log
    local target=$1 log=$2
    CYL_PLATFORM="$platform" CYL_ARCHIVE="$work/$file" GITHUB_PATH="$work/github_path" PATH="$work/bin:$PATH" \
      bash "$work/flutter-$platform/Tests/install-flutter.sh" "$target" > "$log" 2>&1
  }
  if install "$work/wrong-$platform" "$work/flutter.log"; then bad "a wrong Flutter digest is accepted ($platform)"
  else has "$work/flutter.log" "expected" "a wrong Flutter digest is rejected ($platform)"; fi
  if [[ ! -e "$work/wrong-$platform/flutter" ]]; then ok "nothing is unpacked from a rejected archive ($platform)"
  else bad "a rejected archive is unpacked ($platform)"; fi
  digest=$(shasum -a 256 "$work/$file" | cut -d ' ' -f 1)
  sed "s/\"$key\": \"[0-9a-f]*\"/\"$key\": \"$digest\"/" "$work/flutter-$platform/lint/profile.json" > "$work/profile.json"
  cp "$work/profile.json" "$work/flutter-$platform/lint/profile.json"
  : > "$work/github_path"
  if install "$work/right-$platform" "$work/flutter.log"; then ok "the pinned Flutter archive is installed ($platform)"
  else bad "the pinned Flutter archive is not installed ($platform): $(cat "$work/flutter.log")"; fi
  has "$work/github_path" "right-$platform/flutter/bin" "Flutter is added to GITHUB_PATH ($platform)"
done
if CYL_PLATFORM=Darwin-x86_64 PATH="$work/bin:$PATH" bash "$work/flutter-Darwin-arm64/Tests/install-flutter.sh" "$work/intel" > "$work/flutter.log" 2>&1
then bad "an unpinned platform is accepted"; else has "$work/flutter.log" "no pinned Flutter" "an unpinned platform is rejected"; fi
rm "$work/bin/curl" "$work/bin/uname"

# Every workflow takes Flutter by digest: an action would install whatever its channel holds.
if grep -rq 'flutter-action' "$ROOT/.github/workflows"; then bad "a workflow installs Flutter with an action"
else ok "no workflow installs Flutter with an action"; fi
pub_dev="$(awk '/^  pub-dev:/{f=1;next} /^  [a-z]/{f=0} f' "$ROOT/.github/workflows/publish-platforms.yml")"
if [[ "$pub_dev" == *"setup-dart@"*"bash Tests/install-flutter.sh"*"publish-platforms.sh flutter"* ]]
then ok "pub-dev installs the pinned Flutter between setup-dart and the publish"; else bad "pub-dev does not install the pinned Flutter in order"; fi

# run-lifecycle-tests.sh: a launch that dies must not hide the failed checks of the other launches.
mkdir -p "$work/bin"
stub xcrun 'case "$*" in
  *--show-sdk-path*) echo /nowhere ;;
  *simctl\ launch*-exchangeFirst*) echo "launch died" ;;
  *simctl\ launch*-beforeHooks*|*simctl\ launch*-countedOwner*) echo "RESULT: PASS 1 passed" ;;
  *simctl\ launch*) echo "FAIL the check of launch one"; echo "RESULT: FAIL 0 passed, 1 failed" ;;
esac'
stub codesign ':'
if HOME="$work" TMPDIR="$work" PATH="$work/bin:$PATH" bash "$ROOT/Tests/run-lifecycle-tests.sh" stub > "$work/lifecycle.log" 2>&1
then bad "the lifecycle script passes although a launch died"; else ok "the lifecycle script fails when a launch died"; fi
has "$work/lifecycle.log" "run 2 (-exchangeFirst) printed no RESULT line" "the dead launch is named"
has "$work/lifecycle.log" "ERROR: run 1 failed:" "the failed checks of the other launch are still named"
if grep -qF "ERROR: run 2 (-exchangeFirst) failed:" "$work/lifecycle.log"; then bad "the dead launch is reported twice"
else ok "the dead launch is reported once"; fi
rm -f "$work/bin/xcrun" "$work/bin/codesign"

# pr-screenshots (docs/PR-Screenshots.md): which pull requests need screenshots, the comment in CVCM's layout, the upload.
pr="$work/pr"
mkdir -p "$pr/bin" "$pr/upbin" "$pr/shots"
for name in Home-light Home-dark Log-light Log-dark; do echo png > "$pr/shots/$name.png"; done

# needed: an Example or screenshot-tool change, or the label, needs screenshots; documents and other code do not.
needed="$work/needed"
mkdir -p "$needed/docs" "$needed/Example" "$needed/scripts"
(cd "$needed" && git init -q && echo a > docs/a.md && echo a > Example/A.swift && echo a > scripts/free-ram.sh \
  && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base)
base="$(git -C "$needed" rev-parse HEAD)"
decide() { # path, label (true or false): the decision for a new file at the path on top of base
  (cd "$needed" && git reset -q --hard "$base" && git clean -fdq && mkdir -p "$(dirname "$1")" && echo change > "$1" \
    && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm change \
    && HAS_LABEL="$2" bash "$ROOT/scripts/pr-screenshots-needed.sh" "$base" "$(git rev-parse HEAD)" 2> /dev/null)
}
if [[ "$(decide docs/new.md false)" == needed=false ]]; then ok "a documents-only change needs no screenshots"; else bad "a documents-only change needs screenshots"; fi
if [[ "$(decide Example/New.swift false)" == needed=true ]]; then ok "an Example change needs screenshots"; else bad "an Example change does not need screenshots"; fi
if [[ "$(decide scripts/pr-screenshots-upload.sh false)" == needed=true ]]; then ok "a screenshot script change needs screenshots"; else bad "a screenshot script change does not need screenshots"; fi
if [[ "$(decide scripts/free-ram.sh false)" == needed=false ]]; then ok "another script change needs no screenshots"; else bad "another script change needs screenshots"; fi
if [[ "$(decide docs/new.md true)" == needed=true ]]; then ok "the label needs screenshots"; else bad "the label does not need screenshots"; fi

# comment: a stand-in gh records the create (POST) and the update (PATCH) and the body it was given.
cat > "$pr/bin/gh" <<'GH'
#!/bin/sh
case "$*" in
  *--paginate*) printf '%s\n' "$FAKE_IDS" ;;
  *pulls/7*) printf '%s\n' "$FAKE_PR_HEAD" ;;
  *)
    [ -z "${FAKE_CREATE_FAIL:-}" ] || { echo "stub: refused" >&2; exit 1; }
    for a in "$@"; do case "$a" in body=*) printf '%s' "${a#body=}" > "$PR_LOG/body" ;; esac; done
    if [ "${1:-}" = api ] && [ "${2:-}" = -X ]; then echo "PATCH $*" >> "$PR_LOG/calls"; else echo "POST $*" >> "$PR_LOG/calls"; fi
    ;;
esac
GH
chmod +x "$pr/bin/gh"
run_comment() { # extra VAR=value arguments
  rm -f "$pr/calls" "$pr/body" "$pr/err" "$pr/summary"
  env GITHUB_REPOSITORY=ChenYilong/CYLDeallocBlockExecutor GITHUB_RUN_ID=5 GITHUB_SERVER_URL=https://github.com \
    PR_NUMBER=7 HEAD_SHA=1111111111111111111111111111111111111111 HEAD_REPOSITORY=ChenYilong/CYLDeallocBlockExecutor \
    ARTIFACT_URL=https://github.com/ChenYilong/CYLDeallocBlockExecutor/actions/runs/5/artifacts/9 \
    IMAGES_UPLOADED=true IMAGE_SHA=2222222222222222222222222222222222222222 GH_TOKEN=x GITHUB_STEP_SUMMARY="$pr/summary" \
    FAKE_IDS="" FAKE_PR_HEAD=1111111111111111111111111111111111111111 PR_LOG="$pr" PATH="$pr/bin:$PATH" "$@" \
    bash "$ROOT/scripts/pr-screenshots-comment.sh" > /dev/null 2> "$pr/err"
}
run_comment; status=$?
if [[ $status == 0 && "$(grep -c '^POST ' "$pr/calls")" == 1 ]]; then ok "the first comment is created"; else bad "the first comment is not created ($status)"; fi
if [[ "$(head -n 1 "$pr/body")" == "<!-- cyl-example-screenshots -->" ]]; then ok "the comment starts with the marker"; else bad "the comment has no marker"; fi
has "$pr/body" "### Example screenshots" "the comment has CVCM's heading"
has "$pr/body" "Commit 1111111111111111111111111111111111111111, [run 5](https://github.com/ChenYilong/CYLDeallocBlockExecutor/actions/runs/5)." "the comment names the full commit and the run"
has "$pr/body" "<table>" "the images are an HTML table"
if [[ "$(grep -o '<td>' "$pr/body" | wc -l | tr -d ' ')" == 4 ]]; then ok "the table has four cells"; else bad "the table has no four cells"; fi
has "$pr/body" '<td><img src="https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/ci-pr-7-Log-dark.png?v=2222222" width="180" alt="Log-dark"><br>Log-dark</td>' "each image is named per pull request, with the name under it"
has "$pr/body" "?v=2222222" "the image links change with the image commit"
has "$pr/body" "Images of this run: [2222222222222222222222222222222222222222](https://github.com/ChenYilong/ChenYilong/commit/2222222222222222222222222222222222222222)." "the footer links the image repository commit"
if [[ -s "$pr/body" ]] && ! grep -q '^|' "$pr/body"; then ok "the comment has no Markdown table"; else bad "the comment has no body, or still has a Markdown table"; fi

run_comment FAKE_IDS=$'11\n12'
if [[ "$(grep -c '^PATCH ' "$pr/calls")" == 1 ]] && grep -qF 'comments/11' "$pr/calls"; then ok "an existing comment is updated in place"; else bad "the existing comment is not updated in place"; fi
run_comment IMAGES_UPLOADED=false
has "$pr/body" "were not uploaded to the image repository" "without images the comment says so"
if [[ -s "$pr/body" ]] && ! grep -qF '<table>' "$pr/body"; then ok "without images the comment has no table"; else bad "without images the comment has no body, or still has a table"; fi
run_comment ARTIFACT_URL=
has "$pr/body" "No screenshot was produced for commit 1111111111111111111111111111111111111111" "no artifact: the comment says no screenshot was produced"
run_comment "ARTIFACT_URL=https://github.com/ChenYilong/CYLDeallocBlockExecutor/actions/runs/5/artifacts/9 extra"; status=$?
if [[ $status != 0 && ! -s "$pr/calls" ]]; then ok "a link with extra text is refused"; else bad "a link with extra text is accepted"; fi
run_comment IMAGE_SHA=short; status=$?
if [[ $status != 0 && ! -s "$pr/calls" ]]; then ok "an image commit that is not a commit is refused"; else bad "an image commit that is not a commit is accepted"; fi
run_comment HEAD_REPOSITORY=x/fork FAKE_CREATE_FAIL=1; status=$?
if [[ $status == 0 ]]; then has "$pr/err" "could not comment" "a fork's refused comment is only a warning"; else bad "a fork's refused comment fails the job"; fi
run_comment FAKE_CREATE_FAIL=1; status=$?
if [[ $status != 0 ]]; then ok "a refused comment on the same repository fails the job"; else bad "a refused comment on the same repository passes"; fi

run_comment FAKE_PR_HEAD=3333333333333333333333333333333333333333; status=$?
if [[ $status == 0 && ! -s "$pr/calls" && ! -e "$pr/summary" ]]; then ok "a run whose commit is no longer the head writes no comment and no job summary"
else bad "a run whose commit is no longer the head still writes a comment or a job summary"; fi
has "$pr/err" "a newer run writes the comment" "the run names the newer head it leaves to"
run_comment FAKE_PR_HEAD=3333333333333333333333333333333333333333 IMAGES_UPLOADED=false ARTIFACT_URL=; status=$?
if [[ $status == 0 && ! -s "$pr/calls" && ! -e "$pr/summary" ]]; then ok "a superseded run without images or artifact writes nothing"
else bad "a superseded run without images or artifact writes a comment or a job summary"; fi
run_comment FAKE_PR_HEAD=; status=$?
if [[ $status != 0 && ! -s "$pr/calls" ]]; then ok "a comment run whose head is not a commit writes nothing"
else bad "a comment run whose head is not a commit writes, or passes"; fi

# upload: a stand-in gh answers the Git Data calls; the tree must name the images per pull request, under the assets folder.
cat > "$pr/upbin/gh" <<'GH'
#!/bin/sh
echo "$GH_TOKEN $*" >> "$PR_LOG/gh.calls"
case "$*" in
  *pulls/7*) [ -z "${FAKE_PR_FAIL:-}" ] || exit 1; printf '%s\n' "$FAKE_PR_HEAD" ;;
  *"-X PATCH"*) echo "PATCH $*" >> "$PR_LOG/calls" ;;
  *git/blobs*) cat > /dev/null; echo 3333333333333333333333333333333333333333 ;;
  *git/ref/heads*) echo 4444444444444444444444444444444444444444 ;;
  *git/commits/*) echo 5555555555555555555555555555555555555555 ;;
  *git/trees*)
    cat > "$PR_LOG/tree.json"
    if [ -n "${FAKE_SAME_TREE:-}" ]; then echo 5555555555555555555555555555555555555555; else echo 6666666666666666666666666666666666666666; fi ;;
  *git/commits*) cat > /dev/null; echo "COMMIT" >> "$PR_LOG/calls"; echo 7777777777777777777777777777777777777777 ;;
  *) echo "unexpected gh $*" >&2; exit 1 ;;
esac
GH
chmod +x "$pr/upbin/gh"
run_upload() { # extra VAR=value arguments; the run's commit is the head unless FAKE_PR_HEAD says otherwise
  rm -f "$pr/calls" "$pr/gh.calls" "$pr/tree.json" "$pr/out" "$pr/err"
  env GH_TOKEN=image-token PR_TOKEN=job-token PR_NUMBER=7 GITHUB_REPOSITORY=ChenYilong/CYLDeallocBlockExecutor GITHUB_RUN_ID=5 \
    HEAD_SHA=1111111111111111111111111111111111111111 FAKE_PR_HEAD=1111111111111111111111111111111111111111 \
    PR_LOG="$pr" PATH="$pr/upbin:$PATH" "$@" \
    bash "$ROOT/scripts/pr-screenshots-upload.sh" "$pr/shots" > "$pr/out" 2> "$pr/err"
}
run_upload; status=$?
if [[ $status == 0 && "$(cat "$pr/out")" == $'uploaded=true\nsha=7777777777777777777777777777777777777777' ]]; then
  ok "the upload prints the image commit"; else bad "the upload output is not uploaded and sha ($status)"; fi
for name in Home-light Home-dark Log-light Log-dark; do
  has "$pr/tree.json" "CYLDeallocBlockExecutor/docs/assets/ci-pr-7-$name.png" "the upload names $name per pull request"
done
if [[ -s "$pr/tree.json" ]] && ! grep -qF 'docs/assets/pr-' "$pr/tree.json"; then ok "the upload uses no folder per pull request"; else bad "the upload still uses a folder per pull request, or sent no tree"; fi
run_upload FAKE_SAME_TREE=1
if [[ "$(cat "$pr/out")" == $'uploaded=true\nsha=4444444444444444444444444444444444444444' && ! -s "$pr/calls" ]]; then
  ok "unchanged images make no commit and print the head"; else bad "unchanged images do not print the head, or make a commit"; fi
run_upload GH_TOKEN=
if [[ "$(cat "$pr/out")" == uploaded=false ]]; then ok "no token: nothing is uploaded"; else bad "no token: the upload output is wrong"; fi

# The head is read with the job's token, before the first image-repository call. A superseded run makes no blob, tree, commit or
# ref call, so it cannot replace the pictures of the newer head (the bug of PR 119's review). Each case fails without the check.
run_upload; status=$?
if [[ $status == 0 ]] && grep -q '^job-token api repos/ChenYilong/CYLDeallocBlockExecutor/pulls/7 ' "$pr/gh.calls" &&
  grep -q '^image-token api repos/ChenYilong/ChenYilong/git/' "$pr/gh.calls" && ! grep -q '^job-token .*git/' "$pr/gh.calls" &&
  ! grep -q '^image-token .*pulls/' "$pr/gh.calls"; then
  ok "the head is read with the job token, the images with the image token"
else bad "the head or the images are read with the wrong token"; fi
run_upload FAKE_PR_HEAD=3333333333333333333333333333333333333333; status=$?
if [[ $status == 0 && "$(cat "$pr/out")" == uploaded=false ]] && grep -q 'pulls/7' "$pr/gh.calls" && ! grep -q 'git/' "$pr/gh.calls"; then
  ok "a superseded run makes no blob, tree, commit or ref call"
else bad "a superseded run calls the image repository, or its output is wrong ($status)"; fi
has "$pr/err" "a newer run uploads the images" "a superseded run names the newer head it leaves to"
run_upload FAKE_PR_FAIL=1; status=$?
if [[ $status != 0 ]] && grep -q 'pulls/7' "$pr/gh.calls" && ! grep -q 'git/' "$pr/gh.calls"; then
  ok "a run that cannot read the head uploads nothing"
else bad "a run that cannot read the head still calls the image repository or passes ($status)"; fi
run_upload PR_TOKEN=; status=$?
if [[ $status != 0 ]] && ! grep -q 'git/' "$pr/gh.calls" 2> /dev/null; then ok "a run without a token for the head uploads nothing"
else bad "a run without a token for the head calls the image repository or passes ($status)"; fi
run_upload HEAD_SHA=short; status=$?
if [[ $status != 0 ]] && ! grep -q 'git/' "$pr/gh.calls" 2> /dev/null; then ok "a run without a commit uploads nothing"
else bad "a run without a commit calls the image repository or passes ($status)"; fi
run_upload FAKE_PR_HEAD=; status=$?
if [[ $status != 0 ]] && ! grep -q 'git/' "$pr/gh.calls" 2> /dev/null; then ok "a head that is not a commit uploads nothing"
else bad "a head that is not a commit calls the image repository or passes ($status)"; fi
run_upload GITHUB_REPOSITORY=; status=$?
if [[ $status != 0 ]] && ! grep -q 'git/' "$pr/gh.calls" 2> /dev/null; then ok "a run without a repository uploads nothing"
else bad "a run without a repository calls the image repository or passes ($status)"; fi
run_upload PR_NUMBER=7x; status=$?
if [[ $status != 0 ]] && ! grep -q 'git/' "$pr/gh.calls" 2> /dev/null; then ok "a run with a bad pull request number uploads nothing"
else bad "a run with a bad pull request number calls the image repository or passes ($status)"; fi
# A fork (empty secret) skips before it reads the head: a head that cannot be read is not an error there.
run_upload GH_TOKEN= FAKE_PR_FAIL=1; status=$?
if [[ $status == 0 && "$(cat "$pr/out")" == uploaded=false && ! -s "$pr/gh.calls" ]]; then ok "a fork run skips before it reads the head"
else bad "a fork run reads the head before it skips, or fails ($status)"; fi
# The upload step of the comment job gets the job token and the head of the run (the workflow wiring of the checks above).
images_step="$(awk '/- id: images/{f=1} /- name: Create or update the comment/{f=0} f' "$ROOT/.github/workflows/pr-screenshots.yml")"
if [[ "$images_step" == *'PR_TOKEN: ${{ github.token }}'* && "$images_step" == *'HEAD_SHA: ${{ github.event.pull_request.head.sha }}'* ]]; then
  ok "the upload step gets the job token and the head of the run"
else bad "the upload step gets no job token or no head of the run"; fi

exit "$failed"
