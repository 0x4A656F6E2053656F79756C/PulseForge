#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PYTHONPATH="$ROOT/src" python3 -m chartgen train \
  --dataset data/processed/dataset.jsonl \
  --out checkpoints/markov_ngram.json \
  --order 4

