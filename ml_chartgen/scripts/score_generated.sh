#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

while IFS= read -r chart; do
  PYTHONPATH="$ROOT/src" python3 -m chartgen score-reward \
    --model checkpoints/reward_model.pkl \
    --chart "$chart"
done < <(find ../data/charts/generated -maxdepth 1 -type f -name '*.json' | sort)
