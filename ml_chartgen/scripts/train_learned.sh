#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PYTHONPATH="$ROOT/src" python3 -m chartgen train-learned \
  --dataset data/processed/dataset.jsonl \
  --out checkpoints/learned_token_model.pkl \
  --report reports/learned_model_report.md \
  --order 4 \
  --epochs 45 \
  --seed 23
