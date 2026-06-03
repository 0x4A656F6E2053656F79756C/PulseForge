#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import re
import sys
import time
import shutil
from collections import defaultdict
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[1]
ML_ROOT = ROOT / "ml_chartgen"
sys.path.insert(0, str(ML_ROOT / "src"))

from chartgen.neural import rerank_neural_chart  # noqa: E402

TRANSFORMER_GENERATOR_MODEL = ML_ROOT / "checkpoints" / "osu_mania_transformer_h128.pt"
GRU_GENERATOR_MODEL = ML_ROOT / "checkpoints" / "osu_mania_gru_h128.pt"
FINAL_GENERATOR_MODEL = TRANSFORMER_GENERATOR_MODEL if TRANSFORMER_GENERATOR_MODEL.exists() else GRU_GENERATOR_MODEL
FINAL_REWARD_MODEL = ML_ROOT / "checkpoints" / "osu_mania_reward_audio_v4.pkl"
DEFAULT_TEMPERATURE = 0.98
DEFAULT_TOP_K = 40
GENERATION_TAIL_PADDING_SEC = 0.75
OUTPUT_TAIL_PADDING_SEC = 0.12


def safe_name(value: str) -> str:
    value = value.lower()
    value = re.sub(r"[^a-z0-9]+", "_", value)
    return value.strip("_") or "user_song"


def get_audio_duration(audio_path: Path) -> float:
    try:
        import soundfile as sf
    except ImportError:
        return 180.0

    try:
        info = sf.info(str(audio_path))
    except Exception:
        return 180.0
    return max(1.0, float(info.duration))


def estimate_audio_grid(audio_path: Path) -> dict[str, float | str]:
    try:
        import numpy as np
        import soundfile as sf
    except ImportError:
        return {"bpm": 120.0, "offset": 0.0, "confidence": 0.0, "source": "fallback"}

    try:
        samples, sample_rate = sf.read(str(audio_path), dtype="float32", always_2d=True)
    except Exception:
        return {"bpm": 120.0, "offset": 0.0, "confidence": 0.0, "source": "fallback"}

    if samples.size == 0 or sample_rate <= 0:
        return {"bpm": 120.0, "offset": 0.0, "confidence": 0.0, "source": "fallback"}

    mono = samples.mean(axis=1)
    hop = 1024
    frame_count = int(mono.shape[0] // hop)
    if frame_count < 32:
        return {"bpm": 120.0, "offset": 0.0, "confidence": 0.0, "source": "fallback"}

    mono = mono[:frame_count * hop]
    frames = mono.reshape(frame_count, hop)
    rms = np.sqrt(np.mean(frames * frames, axis=1))
    envelope = np.maximum(0.0, np.diff(np.log1p(rms * 50.0), prepend=np.log1p(rms[0] * 50.0)))
    envelope = np.maximum(envelope - np.median(envelope), 0.0)
    peak = float(envelope.max())
    if peak <= 1e-9:
        return {"bpm": 120.0, "offset": 0.0, "confidence": 0.0, "source": "fallback"}
    envelope = envelope / peak

    hop_seconds = hop / float(sample_rate)
    autocorr = np.correlate(envelope, envelope, mode="full")[len(envelope) - 1:]
    best_score = -1.0
    best_lag = 0
    for lag in range(max(2, int(round((60.0 / 220.0) / hop_seconds))), int(round((60.0 / 80.0) / hop_seconds)) + 1):
        if lag * 4 >= autocorr.shape[0]:
            continue
        bpm = 60.0 / (lag * hop_seconds)
        score = float(autocorr[lag] + 0.55 * autocorr[lag * 2] + 0.25 * autocorr[lag * 3] + 0.12 * autocorr[lag * 4])
        if bpm < 105.0:
            score *= 0.88
        if score > best_score:
            best_score = score
            best_lag = lag

    if best_lag <= 0:
        return {"bpm": 120.0, "offset": 0.0, "confidence": 0.0, "source": "fallback"}

    bpm = 60.0 / (best_lag * hop_seconds)
    bpm = max(80.0, min(220.0, bpm))
    step_seconds = 60.0 / bpm / 4.0
    offset = estimate_grid_offset(envelope, hop_seconds, step_seconds)
    confidence = best_score / max(1e-6, float(autocorr[0]))
    return {
        "bpm": round(float(bpm), 3),
        "offset": round(float(offset), 4),
        "confidence": round(float(confidence), 4),
        "source": "audio_onset_autocorr",
    }


def estimate_grid_offset(envelope: Any, hop_seconds: float, step_seconds: float) -> float:
    try:
        import numpy as np
    except ImportError:
        return 0.0

    if step_seconds <= 0.0:
        return 0.0

    best_score = -1.0
    best_offset = 0.0
    frame_count = len(envelope)
    for offset in np.linspace(0.0, step_seconds, 81, endpoint=False):
        grid_times = np.arange(float(offset), frame_count * hop_seconds, step_seconds)
        if grid_times.size == 0:
            continue
        indices = np.clip(np.round(grid_times / hop_seconds).astype(int), 0, frame_count - 1)
        values = []
        for index in indices:
            left = max(0, int(index) - 2)
            right = min(frame_count, int(index) + 3)
            values.append(float(envelope[left:right].max()))
        score = sum(values) / max(1, len(values))
        if score > best_score:
            best_score = score
            best_offset = float(offset)
    return best_offset


def get_level_label(level: int) -> str:
    if level <= 3:
        return "Beginner"
    if level <= 7:
        return "Easy"
    if level <= 10:
        return "Medium"
    if level <= 13:
        return "Hard"
    return "Challenge"


def get_generation_settings(level: int, candidates: int, temperature: float | None, top_k: int) -> tuple[int, float, int]:
    transformer_active = FINAL_GENERATOR_MODEL == TRANSFORMER_GENERATOR_MODEL
    if transformer_active:
        if level >= 18:
            resolved_candidates = 10
        elif level >= 14:
            resolved_candidates = 8
        else:
            resolved_candidates = 6
    elif level >= 18:
        resolved_candidates = 32
    elif level >= 14:
        resolved_candidates = 24
    else:
        resolved_candidates = 12

    resolved_temperature = DEFAULT_TEMPERATURE
    resolved_top_k = DEFAULT_TOP_K
    if 11 <= level <= 13:
        resolved_temperature = 0.92
        resolved_top_k = 32
        resolved_candidates = max(resolved_candidates, 8 if transformer_active else 24)

    if candidates > 0:
        resolved_candidates = candidates
    if temperature is not None:
        resolved_temperature = temperature
    if top_k > 0:
        resolved_top_k = top_k
    return resolved_candidates, resolved_temperature, resolved_top_k


def convert_lane_for_5k(old_lane: int, event_index: int, occupied: set[int]) -> int:
    options = {
        0: [0, 1],
        1: [1, 2],
        2: [3, 2],
        3: [4, 3],
    }.get(old_lane, [old_lane % 5])
    return choose_lane(options, event_index, occupied)


def convert_lane_for_6k(old_lane: int, event_index: int, occupied: set[int]) -> int:
    options = {
        0: [0, 1],
        1: [2, 1],
        2: [3, 4],
        3: [5, 4],
    }.get(old_lane, [old_lane % 6])
    return choose_lane(options, event_index, occupied)


def choose_lane(options: list[int], event_index: int, occupied: set[int]) -> int:
    offset = event_index % len(options)
    for index in range(len(options)):
        lane = options[(offset + index) % len(options)]
        if lane not in occupied:
            return lane
    return options[offset]


def convert_notes_to_key_mode(notes: list[dict[str, Any]], key_mode: int) -> list[dict[str, Any]]:
    if key_mode <= 4:
        return notes

    by_time: dict[float, list[dict[str, Any]]] = defaultdict(list)
    for note in notes:
        by_time[round(float(note.get("time", 0.0)), 3)].append(note)

    converted: list[dict[str, Any]] = []
    event_index = 0
    for note_time in sorted(by_time):
        occupied: set[int] = set()
        group = sorted(by_time[note_time], key=lambda item: int(item.get("lane", 0)))
        for note in group:
            old_lane = int(note.get("lane", 0))
            if key_mode == 5:
                new_lane = convert_lane_for_5k(old_lane, event_index, occupied)
            else:
                new_lane = convert_lane_for_6k(old_lane, event_index, occupied)
            occupied.add(new_lane)
            converted_note = dict(note)
            converted_note["lane"] = new_lane
            converted.append(converted_note)
            event_index += 1

    converted.sort(key=lambda item: (float(item.get("time", 0.0)), int(item.get("lane", 0))))
    return converted


def write_source_chart(
    source_path: Path,
    audio_path: Path,
    title: str,
    artist: str,
    bpm: float,
    duration: float,
) -> None:
    source = {
        "meta": {
            "title": title,
            "artist": artist,
            "bpm": int(round(bpm)),
            "duration": round(duration, 3),
            "difficulty": "AI Source 12",
            "lane_count": 4,
            "key_mode": "4K",
            "audio": str(audio_path),
            "source": "PulseForge user audio AI source",
        },
        "notes": [],
    }
    source_path.parent.mkdir(parents=True, exist_ok=True)
    source_path.write_text(json.dumps(source, indent=2, ensure_ascii=False), encoding="utf-8")


def shift_notes_to_audio_grid(notes: list[dict[str, Any]], offset: float, duration: float) -> list[dict[str, Any]]:
    shifted: list[dict[str, Any]] = []
    latest_start = max(0.0, duration - OUTPUT_TAIL_PADDING_SEC)
    for note in notes:
        start_time = max(0.0, float(note.get("time", 0.0)) + offset)
        if start_time >= latest_start:
            continue
        output = dict(note)
        output["time"] = round(start_time, 3)
        if "end_time" in output:
            end_time = min(duration - OUTPUT_TAIL_PADDING_SEC, max(start_time, float(output.get("end_time", start_time)) + offset))
            if end_time > start_time + 0.055:
                output["end_time"] = round(end_time, 3)
                output["type"] = "hold"
            else:
                output.pop("end_time", None)
                output["type"] = "tap"
        shifted.append(output)
    shifted.sort(key=lambda item: (float(item.get("time", 0.0)), int(item.get("lane", 0))))
    return shifted


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate a PulseForge user-audio AI chart.")
    parser.add_argument("--audio-path", type=Path, required=True)
    parser.add_argument("--audio-meta", required=True)
    parser.add_argument("--title", required=True)
    parser.add_argument("--artist", default="User")
    parser.add_argument("--key-mode", type=int, choices=[4, 5, 6], default=4)
    parser.add_argument("--level", type=int, default=12)
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--bpm", type=float, default=0.0)
    parser.add_argument("--candidates", type=int, default=0)
    parser.add_argument("--seed", type=int, default=0)
    parser.add_argument("--temperature", type=float, default=None)
    parser.add_argument("--top-k", type=int, default=0)
    args = parser.parse_args()

    audio_path = args.audio_path.expanduser().resolve()
    if not audio_path.exists():
        raise FileNotFoundError(audio_path)

    out_dir = args.out_dir.expanduser().resolve()
    out_dir.mkdir(parents=True, exist_ok=True)
    temp_dir = ROOT / "data" / "charts" / ".user_ai_tmp"
    temp_dir.mkdir(parents=True, exist_ok=True)

    title = str(args.title)
    artist = str(args.artist)
    level = max(1, min(30, int(args.level)))
    key_mode = int(args.key_mode)
    label = get_level_label(level)
    base_difficulty = f"AI {label} {level}"
    final_difficulty = base_difficulty if key_mode == 4 else f"AI {key_mode}K {label} {level}"
    duration = get_audio_duration(audio_path)
    grid = estimate_audio_grid(audio_path)
    bpm = float(args.bpm) if float(args.bpm) > 1.0 else float(grid["bpm"])
    grid_offset = 0.0 if float(args.bpm) > 1.0 else float(grid["offset"])
    grid_source = "manual" if float(args.bpm) > 1.0 else str(grid["source"])
    generation_duration = max(1.0, duration - GENERATION_TAIL_PADDING_SEC)
    seed = int(args.seed or (time.time() * 1000) % 1_000_000)
    candidates, temperature, top_k = get_generation_settings(
        level=level,
        candidates=int(args.candidates),
        temperature=args.temperature,
        top_k=int(args.top_k),
    )
    slug = safe_name(title)
    timestamp = time.strftime("%Y%m%d_%H%M%S")

    source_path = temp_dir / f"{slug}_ai_source_{timestamp}.json"
    intermediate_path = temp_dir / f"{slug}_ai_4k_{timestamp}.json"
    final_path = out_dir / f"{slug}_ai_{key_mode}k_{safe_name(label)}_{level:02d}_{timestamp}.json"

    write_source_chart(
        source_path=source_path,
        audio_path=audio_path,
        title=title,
        artist=artist,
        bpm=bpm,
        duration=generation_duration,
    )

    rerank_neural_chart(
        model_path=FINAL_GENERATOR_MODEL,
        reward_model_path=FINAL_REWARD_MODEL,
        source_chart_path=source_path,
        difficulty=base_difficulty,
        out_path=intermediate_path,
        candidates=candidates,
        seed=seed,
        temperature=temperature,
        duration_override=generation_duration,
        top_k=top_k,
    )

    chart = json.loads(intermediate_path.read_text(encoding="utf-8"))
    notes = [note for note in chart.get("notes", []) if isinstance(note, dict)]
    shifted_notes = shift_notes_to_audio_grid(notes, grid_offset, duration)
    chart["notes"] = convert_notes_to_key_mode(shifted_notes, key_mode)
    chart.setdefault("meta", {})
    chart["meta"].update({
        "title": title,
        "artist": artist,
        "bpm": int(round(bpm)),
        "duration": round(duration, 3),
        "difficulty": final_difficulty,
        "lane_count": key_mode,
        "key_mode": f"{key_mode}K",
        "audio": str(args.audio_meta),
        "source": "PulseForge AI ChartGen user_audio neural_rerank",
        "generator_input_audio": str(audio_path),
        "generator_bpm_source": grid_source,
        "generator_bpm_confidence": float(grid["confidence"]),
        "generator_grid_offset_sec": round(grid_offset, 4),
        "generator_generation_duration": round(generation_duration, 3),
        "generator_key_mode": key_mode,
        "generator_model": str(FINAL_GENERATOR_MODEL),
        "reward_model": str(FINAL_REWARD_MODEL),
        "rerank_candidates": candidates,
        "generator_temperature": temperature,
        "generator_top_k": top_k,
    })

    final_path.write_text(json.dumps(chart, indent=2, ensure_ascii=False), encoding="utf-8")
    shutil.rmtree(temp_dir, ignore_errors=True)

    print(f"estimated_bpm={bpm:.3f} grid_offset={grid_offset:.4f} source={grid_source}")
    print(f"generated {len(chart['notes'])} notes")
    print(f"chart: {final_path}")


if __name__ == "__main__":
    main()
