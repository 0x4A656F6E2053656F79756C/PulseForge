#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PYTHONPATH="$ROOT/src" python3 -m chartgen train-neural \
  --dataset data/processed/osu_mania_hard4k.jsonl \
  --out checkpoints/osu_mania_transformer_h128.pt \
  --report reports/osu_mania_transformer_h128_report.md \
  --architecture transformer \
  --seq-len 256 \
  --hidden-size 128 \
  --layers 2 \
  --heads 4 \
  --epochs 8 \
  --batch-size 12 \
  --seed 407
