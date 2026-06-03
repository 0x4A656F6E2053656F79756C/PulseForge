#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PYTHONPATH="$ROOT/src" python3 -m chartgen train-neural \
  --dataset data/processed/dataset.jsonl \
  --out checkpoints/neural_gru_model.pt \
  --report reports/neural_model_report.md \
  --seq-len 192 \
  --epochs 18 \
  --hidden-size 96 \
  --batch-size 16 \
  --seed 41
