#!/usr/bin/env bash
# Run this checkout's timing regressions against the working files or an isolated Git revision.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
if (( $# > 1 )); then
    echo "Usage: $0 [revision]" >&2
    exit 2
fi
if (( $# == 1 )); then
    tree=$(git rev-parse --verify --end-of-options "$1^{tree}")
    target=$(mktemp -d)
    trap 'rm -rf -- "$target"' EXIT
    git archive "$tree" | tar -xf - -C "$target"
    mkdir -p "$target/test/fixtures"
    cp test/fixtures/AsyncClock.lua test/fixtures/MapDraw.lua "$target/test/fixtures/"
    printf 'Testing %s (%s)\n' "$1" "$tree"
    cd "$target"
fi

# Always run both groups, including the known failures on older revisions.
result=0
busted --filter 'world map placement' "$root/Libs/HereBeDragons/HereBeDragons-Pins-2.0.test.lua" || result=1
busted "$root/test/map/Redraw.test.lua" "$root/test/map/Redraw.spec.lua" || result=1
exit "$result"
