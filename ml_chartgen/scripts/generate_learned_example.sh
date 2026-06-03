#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PYTHONPATH="$ROOT/src" python3 -m chartgen generate-learned \
  --model checkpoints/learned_token_model.pkl \
  --source-chart ../data/charts/outfox_serenity/summer_overload_hard_13.json \
  --difficulty "ML Learned Audio 13" \
  --out ../data/charts/generated/summer_overload_learned_audio_13.json \
  --seed 29 \
  --temperature 0.88 \
  --top-k 14
