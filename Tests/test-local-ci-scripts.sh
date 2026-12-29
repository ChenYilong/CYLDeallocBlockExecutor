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

exit "$failed"
