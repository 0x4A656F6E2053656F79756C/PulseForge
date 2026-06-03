#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

"$ROOT/scripts/prepare.sh"
"$ROOT/scripts/train.sh"
"$ROOT/scripts/train_learned.sh"
"$ROOT/scripts/train_neural.sh"
"$ROOT/scripts/report.sh"
"$ROOT/scripts/generate_example.sh"
"$ROOT/scripts/generate_learned_example.sh"
"$ROOT/scripts/generate_neural_example.sh"
"$ROOT/scripts/train_reward.sh"
"$ROOT/scripts/generate_reranked_game_charts.sh"
"$ROOT/scripts/score_generated.sh"
