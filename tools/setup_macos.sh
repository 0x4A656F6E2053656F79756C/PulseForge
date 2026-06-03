#!/usr/bin/env bash
set -euo pipefail

if ! command -v brew >/dev/null 2>&1; then
  echo "Homebrew is required: https://brew.sh"
  exit 1
fi

brew install --cask godot

echo "Godot installed. Run ./tools/run_project.sh from the project root."

