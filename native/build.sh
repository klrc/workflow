#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

engine=${GODOT_BIN:-godot}
if [ -z "${GODOT_BIN:-}" ] && [ -x .local/runs/godot/engine ]; then
    engine=.local/runs/godot/engine
fi
case "$engine" in
    /*|?:/*) ;;
    */*) engine="$PWD/$engine" ;;
esac

case ${1:-macOS} in
    macOS)
        name=libworkflow_markdown.dylib
        compiler=${CC:-clang}
        set -- -dynamiclib -arch arm64 -arch x86_64 -mmacosx-version-min=11.0 \
            -fvisibility=hidden -Wl,-install_name,@rpath/$name
        ;;
    Windows)
        name=workflow_markdown.dll
        compiler=${CC:-gcc}
        set -- -shared -m64 -static-libgcc
        ;;
    *) echo "Usage: ./native/build.sh [macOS|Windows]" >&2; exit 2 ;;
esac

out=godot/markdown/lib
vendor=native/vendor/md4c
mkdir -p .local/runs "$out"
tmp=$(mktemp -d "$PWD/.local/runs/markdown-build-XXXXXX")
trap 'rm -f "$tmp/gdextension_interface.h" "$tmp/license.inc" "$tmp/$name"; rmdir "$tmp"' EXIT

(cd "$tmp" && "$engine" --headless --dump-gdextension-interface)
# Keep the upstream notice in the distributed library, including offline builds.
sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/^/"/' -e 's/$/\\n"/' "$vendor/LICENSE.md" > "$tmp/license.inc"
"$compiler" "$@" -std=c11 -O2 -I"$tmp" -I"$vendor" native/markdown.c \
    "$vendor/md4c.c" "$vendor/md4c-html.c" "$vendor/entity.c" -o "$tmp/$name"
mv -f "$tmp/$name" "$out/$name"
