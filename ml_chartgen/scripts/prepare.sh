#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PYTHONPATH="$ROOT/src" python3 -m chartgen prepare \
  --charts ../data/charts/outfox_serenity \
  --dataset data/processed/dataset.jsonl \
  --manifest data/processed/manifest.json \
  --min-meter 8
