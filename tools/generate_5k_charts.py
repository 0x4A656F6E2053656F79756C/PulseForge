#!/usr/bin/env python3
from __future__ import annotations

import json
import re
from collections import defaultdict
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[1]
SOURCE_DIR = ROOT / "data" / "charts" / "generated"
OUT_DIR = ROOT / "data" / "charts" / "generated_5k"


def safe_name(value: str) -> str:
    value = value.lower()
    value = re.sub(r"[^a-z0-9]+", "_", value)
    return value.strip("_") or "song"


def convert_lane(old_lane: int, event_index: int, occupied: set[int]) -> int:
    options = {
        0: [0, 1],
        1: [1, 2],
        2: [3, 2],
        3: [4, 3],
    }.get(old_lane, [old_lane % 5])

    offset = event_index % len(options)
    for index in range(len(options)):
        lane = options[(offset + index) % len(options)]
        if lane not in occupied:
            return lane
    return options[offset]


def convert_notes(notes: list[dict[str, Any]]) -> list[dict[str, Any]]:
    by_time: dict[float, list[dict[str, Any]]] = defaultdict(list)
    for note in notes:
        by_time[round(float(note.get("time", 0.0)), 3)].append(note)

    converted: list[dict[str, Any]] = []
    event_index = 0
    for time in sorted(by_time):
        occupied: set[int] = set()
        group = sorted(by_time[time], key=lambda item: int(item.get("lane", 0)))
        for note in group:
            old_lane = int(note.get("lane", 0))
            new_lane = convert_lane(old_lane, event_index, occupied)
            occupied.add(new_lane)
            converted_note = dict(note)
            converted_note["lane"] = new_lane
            converted.append(converted_note)
            event_index += 1

    converted.sort(key=lambda item: (float(item["time"]), int(item["lane"])))
    return converted


def convert_chart(path: Path) -> Path:
    data = json.loads(path.read_text(encoding="utf-8"))
    meta = dict(data.get("meta", {}))
    notes = data.get("notes", [])
    if not isinstance(notes, list):
        notes = []

    title = str(meta.get("title", path.stem))
    difficulty = str(meta.get("difficulty", "AI"))
    difficulty = re.sub(r"\bAI\b", "AI 5K", difficulty, count=1)
    if "5K" not in difficulty:
        difficulty = "5K " + difficulty

    meta["difficulty"] = difficulty
    meta["lane_count"] = 5
    meta["key_mode"] = "5K"
    meta["source_4k_chart"] = str(path.relative_to(ROOT))

    out = {
        "meta": meta,
        "notes": convert_notes([note for note in notes if isinstance(note, dict)]),
    }

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    out_path = OUT_DIR / f"{safe_name(title)}_{safe_name(difficulty)}.json"
    out_path.write_text(json.dumps(out, indent=2, ensure_ascii=False), encoding="utf-8")
    return out_path


def main() -> None:
    count = 0
    for path in sorted(SOURCE_DIR.glob("*.json")):
        convert_chart(path)
        count += 1
    print(f"Generated {count} 5K charts in {OUT_DIR}")


if __name__ == "__main__":
    main()
