#!/bin/bash
# Runs the jobs of .github/workflows/ci.yml on this machine, on one commit, in a fresh clone (the `ci-cd` tag of AGENTS.md).
# Use it while GitHub CI is queued or running. It prints one line per job; the logs are in $BASE/logs.
#   ./Tests/run-local-ci.sh [commit, default HEAD]
# The commit of the job `remote` must be pushed (it is fetched from GitHub). Use an APFS volume for TMPDIR, not exFAT.
# The Android job needs JDK 17: CYL_JAVA_HOME (default ~/develop/jdk/jdk-17.0.21+9/Contents/Home) replaces JAVA_HOME, which may point to an older JDK.
# It also needs Android Studio in /Applications on macOS: the job runs gradle.sh without JAVA_HOME, which looks only there.
# Own simulators are named cyl-cdbe-* and are deleted at the end; never shut down other simulators.
# Every job prints "<job> exit=<code>"; a job that could not start (no simulator, no Android SDK, no Flutter) prints exit=127.
# The script exits 1 when any job failed or did not start.
# shellcheck disable=SC2016  # the single-quoted job bodies expand $0 in the child shell on purpose
set -uo pipefail
SRC="$(cd "$(dirname "$0")/.." && pwd)"
SHA="$(git -C "$SRC" rev-parse "${1:-HEAD}")"
BASE="$(mktemp -d "${TMPDIR:-/tmp}/cylci.XXXXXX")"
LOG="$BASE/logs"
mkdir -p "$LOG"
echo "base $BASE, commit $SHA"
git clone -q --no-hardlinks "$SRC" "$BASE/repo" && git -C "$BASE/repo" checkout -q "$SHA" || exit 1
cd "$BASE/repo" || exit 1
{ sw_vers; xcodebuild -version; swift --version; carthage version; node --version; } > "$LOG/versions.log" 2>&1
passed=0 failed='' not_started='' # plain strings: an empty array is "unbound" under set -u in macOS bash 3.2
job() { # name, command...
  local name=$1 start rc
  shift
  start=$(date +%s)
  ( "$@" ) > "$LOG/$name.log" 2>&1
  rc=$?
  echo "$name exit=$rc $(( $(date +%s) - start ))s $(date +%H:%M:%S)"
  if [[ $rc -eq 0 ]]; then passed=$(( passed + 1 )); else failed="$failed $name"; fi
}
skip() { # reason, job names...
  local reason=$1 name
  shift
  for name in "$@"; do echo "$name exit=127 not started: $reason"; not_started="$not_started $name"; done
}
new_sim() { # name -> UDID, booted
  local udid
  udid=$(xcrun simctl create "$1" com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro com.apple.CoreSimulator.SimRuntime.iOS-27-2) || return 1
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" -b > /dev/null 2>&1
  # mobai-app/tap's simslim slims the simulator (owner, 2026-12-18); best effort, the run goes on without it.
  if command -v simslim > /dev/null 2>&1; then simslim on "$udid" > /dev/null 2>&1 || echo "simslim: could not slim $udid" >&2; fi
  echo "$udid"
}
retry() { # attempts, command...: runs the command again after a pause when it fails (network fetches are flaky; a real failure fails every attempt)
  local n=$1 i=1 rc
  shift
  while true; do
    "$@" && return 0
    rc=$?
    # 65: the input is wrong (a pubspec that cannot resolve, a failed build); 126, 127: the command cannot run. Not the network.
    case $rc in 65|126|127) return "$rc" ;; esac
    [[ $i -ge $n ]] && return "$rc"
    echo "retry: attempt $i of $n failed (exit $rc): $*" >&2
    sleep $(( i * 15 ))
    i=$(( i + 1 ))
  done
}
net_check() { # fail fast and say so when a host that a job needs cannot be reached (the jobs otherwise wait 75 s per git clone and report a bare exit code)
  local h i
  for h in "$@"; do
    i=1
    until curl -sSf -o /dev/null --connect-timeout 5 --max-time 15 -I "https://$h"; do
      [[ $i -ge 3 ]] && { echo "error: cannot reach https://$h (network, proxy or sandbox); not a code failure" >&2; return 75; }
      sleep 3
      i=$(( i + 1 ))
    done
  done
}
export -f retry net_check # the jobs below run in child shells
drop_sim() { local udid=$1; xcrun simctl shutdown "$udid" > /dev/null 2>&1; xcrun simctl delete "$udid" > /dev/null 2>&1; }

# The first check, as in the job `changes`: merge conflicts with the base branch stop the run before any job. The base is fetched
# from the origin of SRC (the clone's own origin is SRC, whose base branch can be old).
base_ref="${CYL_BASE_REF:-master}"
rc=2
if git -c http.version=HTTP/1.1 fetch -q "$(git -C "$SRC" remote get-url origin)" "$base_ref"; then
  bash "$SRC/Tests/check-merge-conflicts.sh" FETCH_HEAD "$SHA"
  rc=$?
fi
case $rc in
  0) ;;
  1) echo "stopped before the jobs: merge conflicts with $base_ref"; exit 1 ;;
  *) skip "could not check for merge conflicts with $base_ref" merge-conflicts ;;
esac

job shellcheck bash -c 'set -e; for t in ast-grep shellcheck actionlint detekt pwsh psscriptanalyzer eslint yamllint ruff; do retry 4 bash Tests/lint-tool.sh "$t" > /dev/null; done; bash Tests/check-lint.sh core'
job lint-apple bash -c 'set -e; for t in swiftlint clang-tidy; do retry 4 bash Tests/lint-tool.sh "$t" > /dev/null; done; bash Tests/check-lint.sh apple'
# ArkUI `struct` files: only DevEco Studio's codelinter reads them, so GitHub runs no such job and a Mac without it runs none.
if [[ -d "${DEVECO:-/Applications/DevEco-Studio.app/Contents}/plugins/codelinter" ]]; then job lint-arkui node Tests/lint-arkui.mjs
else echo "lint-arkui: not run, no DevEco Studio"; fi
job node bash -c 'set -e; node Tests/check-no-dependencies.mjs; (cd ReactNative && node --test "test/*.test.ts"); (cd HarmonyOS && node --import ./test/register.mjs --test "test/*.test.ts"); (cd MiniProgram && node --test "test/*.test.js")'
job guards bash -c 'set -e; bash Tests/check-no-docs-images.sh; bash Tests/check-spm-podspec-parity.sh; bash Tests/test-release-bump.sh; bash Tests/test-local-ci-scripts.sh'
job consumers bash Tests/check-spm-consumers.sh
job spm bash -c 'set -e; P="$0/package"; mkdir -p "$P"; cp -R Package.swift CYLDeallocBlockExecutor "$P/"; cd "$P"; xcodebuild build -scheme CYLDeallocBlockExecutor -destination "generic/platform=iOS Simulator" -derivedDataPath "$0/dd-spm" SWIFT_TREAT_WARNINGS_AS_ERRORS=YES' "$BASE"
if U=$(new_sim cyl-cdbe-remote); then job remote bash Tests/check-spm-remote-consumer.sh "$SHA" "$U"; drop_sim "$U"; else skip "simulator create failed" remote; fi
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.version GIT_CONFIG_VALUE_0=HTTP/1.1
job spm-release sh scripts/release.sh spm HEAD
sp_list() { # every SourcePackages folder of the Carthage and the default Xcode DerivedData (the caches persist here, so never delete them)
  { find "$HOME/Library/Caches/org.carthage.CarthageKit/DerivedData" -type d -name SourcePackages -prune
    find "$HOME/Library/Developer/Xcode/DerivedData" -mindepth 2 -maxdepth 2 -type d -name SourcePackages; } 2> /dev/null | sort
}
sp_check() { # list file taken before the build: fail on SourcePackages folders created since (a missing Carthage cache is only noted)
  local cache="$HOME/Library/Caches/org.carthage.CarthageKit/DerivedData" new
  [[ -d "$cache" ]] || echo "note: $cache does not exist"
  new="$(sp_list | grep -vxFf "$1" || true)"
  echo "new SourcePackages folders: ${new:-none}"
  [[ -z "$new" ]] || { echo "error: Carthage resolved Swift packages" >&2; return 1; }
}
sp_list > "$BASE/sp-before.txt"
job carthage bash -c 'set -e; carthage build --no-skip-current --use-xcframeworks --platform iOS; ls Carthage/Build/CYLDeallocBlockExecutor.xcframework'
job carthage-no-packages sp_check "$BASE/sp-before.txt"
rm -rf "$BASE/repo/Carthage"
job example bash -c 'set -e; net_check github.com; retry 4 xcodebuild -resolvePackageDependencies -project .examples/CYLDeallocBlockExecutor-Example.xcodeproj -scheme CYLDeallocBlockExecutor-Example -derivedDataPath "$0/dd-example"; xcodebuild build -project .examples/CYLDeallocBlockExecutor-Example.xcodeproj -scheme CYLDeallocBlockExecutor-Example -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO -derivedDataPath "$0/dd-example"' "$BASE"
FLUTTER="${FLUTTER:-$HOME/develop/flutter/bin/flutter}"
if [[ -x "$FLUTTER" ]]; then job flutter-ios bash -c 'set -e; export PATH="$(dirname "$0"):$PATH"; cd Flutter/example; net_check pub.dev; retry 4 "$0" pub get; "$0" build ios --simulator --debug; test ! -e ios/Podfile' "$FLUTTER"; else skip "flutter not found" flutter-ios; fi
if U=$(new_sim cyl-cdbe-lifecycle); then
  for c in debug release; do job "lifecycle-$c" env CYL_TEST_CONFIGURATION=$c bash Tests/run-lifecycle-tests.sh "$U"; done
  drop_sim "$U"
else skip "simulator create failed" lifecycle-debug lifecycle-release; fi
if [[ -d "$HOME/Library/Android/sdk" ]]; then
  job android env JAVA_HOME="${CYL_JAVA_HOME:-$HOME/develop/jdk/jdk-17.0.21+9/Contents/Home}" ANDROID_HOME="$HOME/Library/Android/sdk" bash -c 'cd Android && ./gradlew :core:test :binding:testDebugUnitTest --console=plain && { out=$(env -u JAVA_HOME bash -x scripts/gradle.sh --version 2>&1); rc=$?; echo "$out"; [[ $rc -eq 0 ]] || exit $rc; echo "$out" | grep -E "export .?JAVA_HOME=" || { echo "error: gradle.sh found no JDK itself (on macOS it looks only in /Applications/Android Studio.app)" >&2; exit 1; }; }'
else skip "no Android SDK at the default place" android; fi
if [[ -x "$FLUTTER" ]]; then job flutter bash -c 'set -e; cd Flutter; net_check pub.dev; retry 4 "$0" pub get; "$0" analyze; "$0" test' "$FLUTTER"; else skip "flutter not found" flutter; fi
if [[ -x "$FLUTTER" ]]; then job lint-dart env FLUTTER="$FLUTTER" bash Tests/check-lint.sh dart; else skip "flutter not found" lint-dart; fi
echo "own simulators left: $(xcrun simctl list devices | grep -c cyl-cdbe-)"
echo "total: $passed passed, $(echo "$failed" | wc -w | tr -d ' ') failed, $(echo "$not_started" | wc -w | tr -d ' ') not started"
[[ -z "$failed" ]] || echo "failed:$failed"
[[ -z "$not_started" ]] || echo "not started:$not_started"
echo ALL DONE
[[ -z "$failed$not_started" ]]
