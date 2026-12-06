#!/usr/bin/env bash
# Runs the project's Gradle wrapper (8.14.3), which works with the Android Gradle
# plugin 8.13. Gradle 9.6 and later cannot apply that plugin (M3, learn-codebase
# 2026-11-29). The wrapper needs JDK 17 or newer (AGP 8.13 needs 17+; the Android
# Studio JBR is 21): set JAVA_HOME to one, or keep the current JAVA_HOME.
# Usage: Android/scripts/gradle.sh test
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ -z "${JAVA_HOME:-}" ]]; then
  for candidate in /usr/lib/jvm/java-17-* /usr/lib/jvm/temurin-17-* \
    "/Applications/Android Studio.app/Contents/jbr/Contents/Home"; do
    if [[ -x "$candidate/bin/java" ]]; then export JAVA_HOME="$candidate"; break; fi
  done
fi
exec "$here/gradlew" -p "$here" "$@"
