#!/usr/bin/env bash
set -euo pipefail

GODOT="${GODOT:-godot}"
OUT="${1:-build/FlybyMotorsports.apk}"
PRESET="${2:---export-debug}"
PROJ_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

mkdir -p "$(dirname "$PROJ_DIR/$OUT")"
"$GODOT" --headless --path "$PROJ_DIR" "$PRESET" "Android" "$OUT"

if [[ -f "$PROJ_DIR/$OUT" ]]; then
  ls -lh "$PROJ_DIR/$OUT"
else
  echo "APK olusmadi: $OUT" >&2
  exit 1
fi
