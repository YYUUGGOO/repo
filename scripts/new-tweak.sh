#!/bin/bash
# Usage: scripts/new-tweak.sh <ios|tvos> <Name> <bundle.id.prefix> [filter-bundle-id]
#   scripts/new-tweak.sh ios MyTweak com.yuugo.me
#   scripts/new-tweak.sh tvos MyTV com.yuugo.me com.apple.PineBoard
# Copies the matching sample (HelloiOS or HelloTV) into tweaks/<Name>, excluding
# build output (.theos, packages), and substitutes names, package id and filter.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

usage() {
    sed -n '2,6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

if [ $# -lt 3 ] || [ $# -gt 4 ]; then
    usage >&2
    exit 2
fi

kind="$1"; name="$2"; prefix="$3"; filter="${4:-}"

case "$kind" in
    ios)  sample="HelloiOS"; default_filter="com.apple.springboard" ;;
    tvos) sample="HelloTV";  default_filter="com.apple.PineBoard" ;;
    *) echo "new-tweak.sh: type must be 'ios' or 'tvos', got '$kind'" >&2; exit 2 ;;
esac

if ! printf '%s' "$name" | grep -Eq '^[A-Za-z][A-Za-z0-9_]*$'; then
    echo "new-tweak.sh: Name must start with a letter and contain only letters, digits, underscore" >&2
    exit 2
fi

if ! printf '%s' "$prefix" | grep -Eq '^[a-z][a-z0-9-]*(\.[a-z][a-z0-9-]*)+$'; then
    echo "new-tweak.sh: bundle id prefix must be lowercase reverse-DNS, e.g. com.yuugo.me" >&2
    exit 2
fi

[ -n "$filter" ] || filter="$default_filter"
if ! printf '%s' "$filter" | grep -Eq '^[A-Za-z][A-Za-z0-9-]*(\.[A-Za-z0-9-]+)+$'; then
    echo "new-tweak.sh: filter bundle id looks invalid: '$filter'" >&2
    exit 2
fi

src="$ROOT/tweaks/$sample"
dest="$ROOT/tweaks/$name"
if [ ! -d "$src" ]; then
    echo "new-tweak.sh: sample directory missing: $src" >&2
    exit 1
fi
if [ -e "$dest" ]; then
    echo "new-tweak.sh: refusing to overwrite existing $dest" >&2
    exit 1
fi

lname="$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')"
pkgid="$prefix.$lname"

mkdir "$dest" || exit 1
# Copy everything except build output.
if ! (cd "$src" && tar --exclude=.theos --exclude=packages -cf - .) | (cd "$dest" && tar -xf -); then
    echo "new-tweak.sh: copy failed" >&2
    rm -rf "$dest"
    exit 1
fi

mv "$dest/$sample.plist" "$dest/$name.plist"

# Substitute names in the copied files. Sample package ids are com.example.<lower>; the new id is the prefix you pass.
for f in "$dest"/Makefile "$dest"/*.x "$dest"/control "$dest/$name.plist"; do
    [ -f "$f" ] || continue
    sed -i '' \
        -e "s/com\.example\.$(printf '%s' "$sample" | tr '[:upper:]' '[:lower:]')/$pkgid/g" \
        -e "s/$sample/$name/g" \
        "$f"
done
# Default maintainer and author for new tweaks.
if [ -f "$dest/control" ]; then
    sed -i '' -e 's/^Maintainer: .*/Maintainer: yuugo/' -e 's/^Author: .*/Author: yuugo/' "$dest/control"
fi
# Filter: replace the sample's filter bundle id in the plist only.
sed -i '' -e "s/$(printf '%s' "$default_filter" | sed 's/\./\\./g')/$filter/g" "$dest/$name.plist"

echo "Created $dest"
echo "  package id:  $pkgid"
echo "  filter:      $filter"
echo "Build it with: $ROOT/scripts/build.sh $name"
