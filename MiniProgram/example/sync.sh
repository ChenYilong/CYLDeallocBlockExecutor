#!/usr/bin/env bash
# Copies the library (MiniProgram/*.js) into the project: a mini program cannot require files outside its root.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p miniprogram/cyl
# Every library file, not a list by hand: a new module was left out once and the example did not load.
cp ../*.js miniprogram/cyl/
echo "synced MiniProgram/*.js into example/miniprogram/cyl"
