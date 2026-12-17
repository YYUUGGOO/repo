#!/bin/sh
# Builds and runs the Foundation-only unit tests on the Mac. Output goes to tests/build/.
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"
OUT="$DIR/build"
mkdir -p "$OUT"
clang -fobjc-arc -fmodules -Wall -Wextra -Werror \
    -Wno-unused-parameter \
    "$DIR/../Shared/SSCSettings.m" "$DIR/SSCSettingsTests.m" \
    -framework Foundation -o "$OUT/SSCSettingsTests"
# Fixed time zone so the formatting assertions are stable.
TZ=UTC "$OUT/SSCSettingsTests"
