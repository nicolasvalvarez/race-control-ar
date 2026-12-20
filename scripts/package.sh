#!/usr/bin/env bash
# Empaquetador para CI / Linux (Content Manager ZIP)
set -euo pipefail
cd "$(dirname "$0")/.."
REPO_ROOT="$(pwd)"

VERSION=$(sed -n 's/^VERSION *= *//p' src/race_control_ar/manifest.ini | tr -d '\r')
OUT="$REPO_ROOT/dist/RaceControlArgentina-v${VERSION}-CM.zip"
STAGE=$(mktemp -d)

mkdir -p "$STAGE/apps/lua" "$REPO_ROOT/dist"
cp -r src/race_control_ar "$STAGE/apps/lua/"
rm -f "$STAGE/apps/lua/race_control_ar/league_profile.ini"
rm -f "$STAGE/apps/lua/race_control_ar/logs/"*.txt "$STAGE/apps/lua/race_control_ar/logs/"*.csv "$STAGE/apps/lua/race_control_ar/logs/.gitkeep"
rm -f "$OUT"

if command -v zip >/dev/null 2>&1; then
  (cd "$STAGE" && zip -qr "$OUT" apps)
else
  python3 -c "
import os, zipfile
with zipfile.ZipFile('$OUT', 'w', zipfile.ZIP_DEFLATED) as z:
    for r, _, fs in os.walk('$STAGE'):
        for f in fs:
            p = os.path.join(r, f)
            z.write(p, os.path.relpath(p, '$STAGE'))
"
fi

rm -rf "$STAGE"
echo "Generated: $OUT"
