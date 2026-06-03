#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

ARGS=(
  --dataset data/processed/dataset.jsonl
  --out checkpoints/reward_model.pkl
  --report reports/reward_model_report.md
  --seed 31
)

for generated_dir in ../data/charts/generated ../data/charts/generated_6k; do
  while IFS= read -r chart; do
    ARGS+=(--extra-negative-chart "$chart")
  done < <(find "$generated_dir" -maxdepth 1 -type f -name '*.json' 2>/dev/null | sort)
done

PYTHONPATH="$ROOT/src" python3 -m chartgen train-reward "${ARGS[@]}"
