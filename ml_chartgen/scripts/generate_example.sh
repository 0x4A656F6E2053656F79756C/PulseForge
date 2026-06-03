#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PYTHONPATH="$ROOT/src" python3 -m chartgen generate \
  --model checkpoints/markov_ngram.json \
  --source-chart ../data/charts/outfox_serenity/summer_overload_hard_13.json \
  --difficulty "ML Audio Draft 13" \
  --out ../data/charts/generated/summer_overload_ml_audio_draft_13.json \
  --seed 17 \
  --temperature 0.9
