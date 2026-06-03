#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "Project: $ROOT"

for cmd in git python3 brew; do
  if command -v "$cmd" >/dev/null 2>&1; then
    printf "ok   %-8s %s\n" "$cmd" "$(command -v "$cmd")"
  else
    printf "miss %-8s\n" "$cmd"
  fi
done

if command -v godot >/dev/null 2>&1; then
  printf "ok   %-8s %s\n" "godot" "$(command -v godot)"
elif command -v godot4 >/dev/null 2>&1; then
  printf "ok   %-8s %s\n" "godot4" "$(command -v godot4)"
elif [[ -x "/Applications/Godot.app/Contents/MacOS/Godot" ]]; then
  printf "ok   %-8s %s\n" "Godot.app" "/Applications/Godot.app/Contents/MacOS/Godot"
else
  echo "miss godot   Install with ./tools/setup_macos.sh or download Godot 4 for macOS."
fi

if [[ -d "$ROOT/assets/audio/outfox_serenity" && -d "$ROOT/data/charts/outfox_serenity" ]]; then
  echo "ok   content  OutFox Serenity assets exist"
else
  echo "miss content  run ./tools/import_outfox_serenity.py"
fi

generated_count="$(find "$ROOT/data/charts/generated" -maxdepth 1 -type f -name '*.json' 2>/dev/null | wc -l | tr -d ' ')"
if [[ "$generated_count" -gt 0 ]]; then
  echo "ok   ai charts $generated_count generated charts"
else
  echo "miss ai charts run ./ml_chartgen/scripts/generate_reranked_game_charts.sh"
fi
