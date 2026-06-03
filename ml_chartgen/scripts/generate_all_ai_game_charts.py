#!/usr/bin/env python3
from __future__ import annotations

import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROJECT_ROOT = ROOT.parent
sys.path.insert(0, str(ROOT / "src"))

from chartgen.core import parse_meter  # noqa: E402
from chartgen.neural import rerank_neural_chart  # noqa: E402

TRANSFORMER_GENERATOR_MODEL = ROOT / "checkpoints" / "osu_mania_transformer_h128.pt"
GRU_GENERATOR_MODEL = ROOT / "checkpoints" / "osu_mania_gru_h128.pt"
FINAL_GENERATOR_MODEL = TRANSFORMER_GENERATOR_MODEL if TRANSFORMER_GENERATOR_MODEL.exists() else GRU_GENERATOR_MODEL
FINAL_REWARD_MODEL = ROOT / "checkpoints" / "osu_mania_reward_audio_v4.pkl"


@dataclass(frozen=True)
class SourceChart:
    path: Path
    slug: str
    title: str
    difficulty: str
    meter: int
    note_count: int


def safe_name(value: str) -> str:
    value = value.lower()
    value = re.sub(r"[^a-z0-9]+", "_", value)
    return value.strip("_") or "song"


def load_sources(charts_dir: Path) -> dict[str, list[SourceChart]]:
    grouped: dict[str, list[SourceChart]] = {}
    for path in sorted(charts_dir.glob("*.json")):
        data = json.loads(path.read_text(encoding="utf-8"))
        meta = data.get("meta", {})
        title = str(meta.get("title", path.stem))
        difficulty = str(meta.get("difficulty", "Unknown"))
        meter = parse_meter(difficulty) or 0
        source = SourceChart(
            path=path,
            slug=safe_name(title),
            title=title,
            difficulty=difficulty,
            meter=meter,
            note_count=len(data.get("notes", [])),
        )
        grouped.setdefault(title, []).append(source)
    return grouped


def choose_standard_chart(charts: list[SourceChart]) -> SourceChart:
    playable = [chart for chart in charts if chart.meter >= 8]
    if not playable:
        playable = charts
    return min(playable, key=lambda chart: (abs(chart.meter - 12), -chart.meter, chart.note_count))


def choose_challenge_chart(charts: list[SourceChart]) -> SourceChart:
    return max(charts, key=lambda chart: (chart.meter, chart.note_count))


def generate_for_song(
    title: str,
    charts: list[SourceChart],
    model_path: Path,
    reward_model_path: Path,
    out_dir: Path,
    candidates: int,
    seed_base: int,
) -> None:
    standard = choose_standard_chart(charts)
    challenge = choose_challenge_chart(charts)
    hard_meter = max(8, min(13, standard.meter or 12))
    challenge_meter = max(13, challenge.meter or hard_meter + 2)
    slug = standard.slug

    jobs = [
        {
            "source": standard,
            "difficulty": f"AI Hard {hard_meter}",
            "out": out_dir / f"{slug}_ai_hard_{hard_meter}.json",
            "seed": seed_base,
        },
        {
            "source": challenge,
            "difficulty": f"AI Challenge {challenge_meter}",
            "out": out_dir / f"{slug}_ai_challenge_{challenge_meter}.json",
            "seed": seed_base + 1009,
        },
    ]

    print(f"\n=== {title} ===")
    for job in jobs:
        source = job["source"]
        meter = parse_meter(str(job["difficulty"])) or 12
        transformer_active = model_path == TRANSFORMER_GENERATOR_MODEL
        if transformer_active:
            candidates_for_job = max(candidates, 8 if meter >= 14 else 6)
        else:
            candidates_for_job = max(candidates, 24 if meter >= 14 else 12)
        temperature = 0.92 if 11 <= meter <= 13 else 0.98
        top_k = 32 if 11 <= meter <= 13 else 40
        print(f"{job['difficulty']} from {source.path.name} ({source.difficulty})")
        rerank_neural_chart(
            model_path=model_path,
            reward_model_path=reward_model_path,
            source_chart_path=source.path,
            difficulty=str(job["difficulty"]),
            out_path=job["out"],
            candidates=candidates_for_job,
            seed=int(job["seed"]),
            temperature=temperature,
            duration_override=None,
            top_k=top_k,
        )


def main() -> None:
    charts_dir = PROJECT_ROOT / "data" / "charts" / "outfox_serenity"
    out_dir = PROJECT_ROOT / "data" / "charts" / "generated"
    model_path = FINAL_GENERATOR_MODEL
    reward_model_path = FINAL_REWARD_MODEL
    out_dir.mkdir(parents=True, exist_ok=True)

    grouped = load_sources(charts_dir)
    for index, title in enumerate(sorted(grouped), start=1):
        generate_for_song(
            title=title,
            charts=grouped[title],
            model_path=model_path,
            reward_model_path=reward_model_path,
            out_dir=out_dir,
            candidates=12,
            seed_base=1000 + index * 211,
        )


if __name__ == "__main__":
    main()
