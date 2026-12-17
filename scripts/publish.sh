#!/bin/bash
# Usage: scripts/publish.sh [tweak...]        (default: ScreenSaverClock)
#
# For each tweak:
#   - if docs/debs already has this package, version and architecture, the build is skipped:
#     "already published; bump the version to release changes";
#   - otherwise it builds with SSC_REQUIRE_ACTOOL=1 (the build fails rather than ship the flat
#     fallback icon), and adds the .deb to docs/debs/;
#   - every Mach-O file in the deb must carry an LC_UUID load command, or publishing fails;
#   - copies the depiction assets into docs/depictions/<package>/;
#   - regenerates the repo index.
#
# This script never commits or pushes. It prints the git commands to run.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOCS="$ROOT/docs"
PY=/usr/bin/python3
[ $# -gt 0 ] || set -- ScreenSaverClock

# Fails if any Mach-O file in the deb has no LC_UUID (dyld can refuse such binaries).
check_uuids() {
    local deb="$1" tmp bad=0 f
    tmp="$(mktemp -d)" || return 1
    dpkg-deb -x "$deb" "$tmp" || { rm -rf "$tmp"; return 1; }
    while IFS= read -r -d '' f; do
        if file -b "$f" | grep -q "Mach-O"; then
            if ! otool -l "$f" | grep -q "cmd LC_UUID"; then
                echo "publish.sh: no LC_UUID in ${f#$tmp/}" >&2
                bad=1
            fi
        fi
    done < <(find "$tmp" -type f -print0)
    rm -rf "$tmp"
    return $bad
}

published=()
for name in "$@"; do
    dir="$ROOT/tweaks/$name"
    if [ ! -f "$dir/control" ]; then
        echo "publish.sh: no tweak named '$name' under $ROOT/tweaks" >&2
        exit 2
    fi
    pkg="$(sed -n 's/^Package: //p' "$dir/control" | head -1)"
    ver="$(sed -n 's/^Version: //p' "$dir/control" | head -1)"
    arch="$(sed -n 's/^Architecture: //p' "$dir/control" | head -1)"
    case "$pkg" in
        com.example.*) echo "publish.sh: refusing $pkg (com.example.* ids are samples)" >&2; exit 2 ;;
        "") echo "publish.sh: $dir/control has no Package field" >&2; exit 2 ;;
    esac
    if [ ! -f "$dir/repo/details.md" ] || [ ! -f "$dir/repo/icon.png" ] || [ ! -f "$dir/screenshot.png" ]; then
        echo "publish.sh: $name needs repo/details.md, repo/icon.png and screenshot.png" >&2
        exit 2
    fi

    target="$DOCS/debs/${pkg}_${ver}_${arch}.deb"
    if [ -f "$target" ]; then
        echo "==> $pkg $ver ($arch) already published; bump the version to release changes"
        deb="$target"
    else
        echo "==> Building $name (SSC_REQUIRE_ACTOOL=1)"
        if ! (cd "$ROOT" && SSC_REQUIRE_ACTOOL=1 scripts/build.sh "$name"); then
            echo "publish.sh: build failed for $name. Nothing was published." >&2
            exit 1
        fi
        deb="$(ls -t "$dir"/packages/*.deb 2>/dev/null | head -1)"
        if [ -z "$deb" ]; then
            echo "publish.sh: no .deb produced for $name" >&2
            exit 1
        fi
        echo "==> Adding $(basename "$deb")"
        if ! $PY "$ROOT/scripts/repo_index.py" add-deb "$deb" "$DOCS"; then
            echo "publish.sh: $name not added. See the message above." >&2
            exit 1
        fi
        deb="$target"
    fi

    if ! check_uuids "$deb"; then
        echo "publish.sh: $(basename "$deb") has a Mach-O without LC_UUID. Not publishing." >&2
        exit 1
    fi
    echo "    LC_UUID present in every Mach-O file of $(basename "$deb")"

    dest="$DOCS/depictions/$pkg"
    mkdir -p "$dest"
    cp "$dir/repo/icon.png" "$dest/icon.png"
    cp "$dir/screenshot.png" "$dest/screenshot.png"
    cp "$dir/repo/details.md" "$dest/details.md"
    if [ -f "$dir/repo/changelog.md" ]; then
        cp "$dir/repo/changelog.md" "$dest/changelog.md"
    else
        rm -f "$dest/changelog.md"
    fi
    published+=("$pkg")
done

echo "==> Regenerating the repo index"
"$ROOT/scripts/update-repo.sh" "$DOCS" || exit 1

echo "==> Done. Packages published or kept: ${published[*]}"
echo "Review, then run these to publish (not run by this script):"
echo "  git -C \"$ROOT\" add docs tweaks/ScreenSaverClock scripts README.md .gitignore"
echo "  git -C \"$ROOT\" commit -m \"Publish ${published[*]}\""
echo "  git -C \"$ROOT\" push origin main"
