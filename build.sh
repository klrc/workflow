#!/bin/sh
set -eu
cd "$(dirname "$0")"

platform=${1:-macOS}
case "$platform" in
    macOS|Windows) ;;
    *) echo "Usage: ./build.sh [macOS|Windows]" >&2; exit 2 ;;
esac

engine=${GODOT_BIN:-godot}
if [ -z "${GODOT_BIN:-}" ] && [ -x .local/runs/godot/engine ]; then
    engine=.local/runs/godot/engine
fi

mkdir -p .local/runs/godot/build
./native/build.sh "$platform"
"$engine" --headless --path godot --import
"$engine" --headless --path godot --export-release "$platform"
