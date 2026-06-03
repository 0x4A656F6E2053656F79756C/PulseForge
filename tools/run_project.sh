#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ -n "${GODOT_BIN:-}" ]]; then
  GODOT="$GODOT_BIN"
elif command -v godot >/dev/null 2>&1; then
  GODOT="$(command -v godot)"
elif command -v godot4 >/dev/null 2>&1; then
  GODOT="$(command -v godot4)"
elif [[ -x "/Applications/Godot.app/Contents/MacOS/Godot" ]]; then
  GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
else
  echo "Godot not found. Install it with ./tools/setup_macos.sh or set GODOT_BIN=/path/to/Godot."
  exit 1
fi

missing_import=0
while IFS= read -r asset; do
  if [[ ! -f "$asset.import" ]]; then
    missing_import=1
  fi
done < <(find "$ROOT/assets" -type f \( -name '*.wav' -o -name '*.ogg' -o -name '*.svg' \))

if [[ "$missing_import" -eq 1 ]]; then
  echo "Importing Godot assets once..."
  "$GODOT" --headless --editor --path "$ROOT" --quit
fi

exec "$GODOT" --path "$ROOT" "$@"
