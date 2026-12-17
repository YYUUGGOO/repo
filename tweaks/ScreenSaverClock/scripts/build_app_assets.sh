#!/bin/sh
# Compiles the settings app's asset catalog with actool for appletvos and writes a
# Resources directory with Assets.car and an Info.plist that merges actool's partial plist.
#
# If actool cannot compile for appletvos (on a Mac without the tvOS simulator runtime it
# exits 0 with no output, or fails with "No available simulator runtimes"), the script falls
# back to flat icons from App/Fallback and prints a WARNING. Set SSC_REQUIRE_ACTOOL=1 to fail
# instead.
#
# Usage: build_app_assets.sh <App dir> <output dir>
set -e
APP_DIR="$1"
OUT="$2"
if [ -z "$APP_DIR" ] || [ -z "$OUT" ]; then
    echo "usage: $0 <App dir> <output dir>" >&2
    exit 2
fi
RES="$OUT/Resources"
PARTIAL="$OUT/partial-info.plist"
LOG="$OUT/actool.log"
rm -rf "$RES" "$PARTIAL" "$LOG"
mkdir -p "$RES"

merge_info() {
    # $1 = extra plist to merge ("" for none)
    python3 - "$APP_DIR/Info.plist" "$1" "$RES/Info.plist" <<'PY'
import os, plistlib, sys
base_path, extra_path, out_path = sys.argv[1:4]
with open(base_path, "rb") as f:
    info = plistlib.load(f)
if extra_path and os.path.exists(extra_path):
    with open(extra_path, "rb") as f:
        info.update(plistlib.load(f))
with open(out_path, "wb") as f:
    plistlib.dump(info, f)
print("Info.plist written with keys:", sorted(info.keys()))
PY
}

set +e
xcrun actool "$APP_DIR/Assets.xcassets" \
    --compile "$RES" \
    --platform appletvos \
    --target-device tv \
    --minimum-deployment-target 15.0 \
    --app-icon AppIcon \
    --output-partial-info-plist "$PARTIAL" \
    --output-format human-readable-text \
    --warnings --errors --notices >"$LOG" 2>&1
ACTOOL_RC=$?
set -e

if [ "$ACTOOL_RC" -eq 0 ] && [ -f "$RES/Assets.car" ]; then
    python3 - "$APP_DIR/Info.plist" "$PARTIAL" "$RES/Info.plist" <<'PY'
import plistlib, sys
base_path, partial_path, out_path = sys.argv[1:4]
with open(base_path, "rb") as f:
    info = plistlib.load(f)
with open(partial_path, "rb") as f:
    partial = plistlib.load(f)
info.update(partial)
with open(out_path, "wb") as f:
    plistlib.dump(info, f)
print("actool partial merged, keys:", sorted(partial.keys()))
PY
    echo "assets: Assets.car compiled for appletvos"
    exit 0
fi

if [ "${SSC_REQUIRE_ACTOOL:-0}" = "1" ]; then
    echo "actool did not produce Assets.car for appletvos (rc=$ACTOOL_RC). Log:" >&2
    cat "$LOG" >&2
    exit 1
fi

echo "WARNING: actool did not produce Assets.car for appletvos (rc=$ACTOOL_RC; log: $LOG)." >&2
echo "WARNING: using flat fallback icons from $APP_DIR/Fallback. Not the layered tvOS icon." >&2
cp "$APP_DIR"/Fallback/AppIcon.png "$APP_DIR"/Fallback/AppIcon@2x.png "$RES/"
merge_info "$APP_DIR/Info-fallback.plist"
echo "assets: fallback icons used"
