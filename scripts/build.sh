#!/bin/bash
# Usage: scripts/build.sh [tweak-name|all] [extra make args...]
#   scripts/build.sh all
#   scripts/build.sh HelloiOS
#   scripts/build.sh HelloiOS THEOS_PACKAGE_SCHEME=          # rootful
# Runs `make clean package FINALPACKAGE=1` in each tweak, stops at the first failure.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/env.sh"
# Archives get zero timestamps, so repeated builds of the same source are byte-identical.
export ZERO_AR_DATE=1

target="${1:-all}"
[ $# -gt 0 ] && shift

if [ "$target" = "all" ]; then
    names=()
    for dir in "$ROOT"/tweaks/*/; do
        [ -f "$dir/Makefile" ] && names+=("$(basename "$dir")")
    done
else
    if [ ! -f "$ROOT/tweaks/$target/Makefile" ]; then
        echo "build.sh: no tweak named '$target' under $ROOT/tweaks" >&2
        exit 2
    fi
    names=("$target")
fi

if [ "${#names[@]}" -eq 0 ]; then
    echo "build.sh: no tweaks found under $ROOT/tweaks" >&2
    exit 2
fi

built=()
for name in "${names[@]}"; do
    echo "==> Building $name"
    if ! (cd "$ROOT/tweaks/$name" && make clean package FINALPACKAGE=1 "$@"); then
        echo "build.sh: FAILED building $name" >&2
        exit 1
    fi
    newest="$(ls -t "$ROOT/tweaks/$name"/packages/*.deb 2>/dev/null | head -1)"
    if [ -z "$newest" ]; then
        echo "build.sh: $name reported success but produced no .deb" >&2
        exit 1
    fi
    built+=("$newest")
done

echo "==> Packages:"
for deb in "${built[@]}"; do
    echo "$deb"
done
