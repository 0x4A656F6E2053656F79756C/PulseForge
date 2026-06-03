from __future__ import annotations

import json
import math
import random
import re
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

BOS = "<BOS>"
REST_TOKEN = "0:0:0"
GRID_DIVISION = 4
HOLD_MIN_DURATION = 0.055
AUDIO_FEATURE_LEVELS = 4
MAX_LANE_COUNT = 6


def read_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def write_json(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2), encoding="utf-8")


def write_jsonl(path: Path, rows: list[dict[str, Any]]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8") as handle:
        for row in rows:
            handle.write(json.dumps(row, separators=(",", ":")) + "\n")


def read_jsonl(path: Path) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    with path.open("r", encoding="utf-8") as handle:
        for line in handle:
            line = line.strip()
            if line:
                rows.append(json.loads(line))
    return rows


def parse_meter(value: str) -> int | None:
    matches = re.findall(r"\d+", value)
    if not matches:
        return None
    return int(matches[-1])


def difficulty_bucket(value: str) -> str:
    label = value.lower()
    meter = parse_meter(value)
    if "beginner" in label:
        return "beginner"
    if "easy" in label:
        return "easy"
    if "medium" in label or "normal" in label:
        return "medium"
    if "hard" in label:
        return "hard"
    if "expert" in label:
        return "expert"
    if "challenge" in label or "maniac" in label:
        return "challenge"
    if meter is None:
        return "medium"
    if meter <= 3:
        return "beginner"
    if meter <= 7:
        return "easy"
    if meter <= 10:
        return "medium"
    if meter <= 13:
        return "hard"
    if meter <= 16:
        return "expert"
    return "challenge"


def make_token(tap_mask: int, hold_start_mask: int, hold_end_mask: int) -> str:
    return f"{tap_mask}:{hold_start_mask}:{hold_end_mask}"


def parse_token(token: str) -> tuple[int, int, int]:
    left, middle, right = token.split(":")
    return int(left), int(middle), int(right)


def mask_lanes(mask: int, lane_count: int = MAX_LANE_COUNT) -> list[int]:
    lane_count = max(1, min(MAX_LANE_COUNT, lane_count))
    return [lane for lane in range(lane_count) if mask & (1 << lane)]


def set_lane_mask(mask: int, lane: int) -> int:
    return mask | (1 << lane)


def get_chart_lane_count(meta: dict[str, Any], notes: list[Any]) -> int:
    try:
        lane_count = int(meta.get("lane_count", meta.get("keys", 4)))
    except (TypeError, ValueError):
        lane_count = 4

    for note in notes:
        if not isinstance(note, dict):
            continue
        try:
            lane_count = max(lane_count, int(note.get("lane", -1)) + 1)
        except (TypeError, ValueError):
            continue

    return max(4, min(MAX_LANE_COUNT, lane_count))


def get_step_seconds(bpm: float) -> float:
    bpm = bpm if bpm > 1.0 else 120.0
    return 60.0 / bpm / GRID_DIVISION


def guess_project_root(charts_dir: Path) -> Path:
    if charts_dir.name == "charts" and charts_dir.parent.name == "data":
        return charts_dir.parent.parent
    if charts_dir.parent.name == "charts" and charts_dir.parent.parent.name == "data":
        return charts_dir.parent.parent.parent
    return charts_dir.parent


def guess_project_root_from_chart(path: Path) -> Path:
    for parent in path.parents:
        if parent.name == "data":
            return parent.parent
    return path.parent


def resolve_audio_path(audio: str, project_root: Path) -> Path | None:
    if not audio:
        return None
    if audio.startswith("res://"):
        return project_root / audio.removeprefix("res://")
    if audio.startswith("user://"):
        user_root = Path.home() / "Library" / "Application Support" / "Godot" / "app_userdata" / "PulseForge"
        return user_root / audio.removeprefix("user://")
    path = Path(audio)
    if path.is_absolute():
        return path
    return project_root / path


def quantize_feature_values(values: Any, levels: int = AUDIO_FEATURE_LEVELS) -> list[int]:
    try:
        import numpy as np
    except ImportError:
        return [0 for _value in values]

    array = np.asarray(values, dtype=np.float32)
    if array.size == 0:
        return []
    scale = float(np.percentile(array, 95))
    if scale <= 1e-9:
        scale = float(array.max())
    if scale <= 1e-9:
        return [0 for _value in array]
    quantized = np.clip(np.floor((array / scale) * levels), 0, levels - 1).astype(int)
    return [int(value) for value in quantized]


def default_audio_features(length: int, available: bool, source: str = "") -> dict[str, Any]:
    return {
        "audio_features_available": available,
        "audio_feature_source": source,
        "audio_energy": [0] * length,
        "audio_onset": [0] * length,
        "audio_feature_bins": ["0:0"] * length,
    }


def extract_audio_features(audio_path: Path, step_seconds: float, length: int) -> dict[str, Any]:
    if not audio_path.exists():
        return default_audio_features(length, False, str(audio_path))

    try:
        import numpy as np
        import soundfile as sf
    except ImportError:
        return default_audio_features(length, False, str(audio_path))

    try:
        samples, sample_rate = sf.read(str(audio_path), dtype="float32", always_2d=True)
    except Exception:
        return default_audio_features(length, False, str(audio_path))

    if samples.size == 0:
        return default_audio_features(length, False, str(audio_path))

    mono = samples.mean(axis=1)
    samples_per_step = max(1, int(round(step_seconds * sample_rate)))
    required = length * samples_per_step
    if mono.shape[0] < required:
        mono = np.pad(mono, (0, required - mono.shape[0]))
    else:
        mono = mono[:required]

    frames = mono.reshape(length, samples_per_step)
    rms = np.sqrt(np.mean(frames * frames, axis=1))
    onset = np.maximum(0.0, np.diff(rms, prepend=rms[0]))
    energy_bins = quantize_feature_values(rms)
    onset_bins = quantize_feature_values(onset)

    return {
        "audio_features_available": True,
        "audio_feature_source": str(audio_path),
        "audio_energy": energy_bins,
        "audio_onset": onset_bins,
        "audio_feature_bins": [f"{energy}:{onset}" for energy, onset in zip(energy_bins, onset_bins)],
    }


def quantize_chart(path: Path, chart_root: Path, project_root: Path, include_audio_features: bool) -> dict[str, Any] | None:
    raw = read_json(path)
    meta = raw.get("meta", {})
    notes = raw.get("notes", [])
    if not isinstance(meta, dict) or not isinstance(notes, list):
        return None
    lane_count = get_chart_lane_count(meta, notes)

    bpm = float(meta.get("bpm", 120.0) or 120.0)
    duration = float(meta.get("duration", 0.0) or 0.0)
    step_seconds = get_step_seconds(bpm)

    last_note_time = 0.0
    for note in notes:
        if isinstance(note, dict):
            last_note_time = max(last_note_time, float(note.get("end_time", note.get("time", 0.0))))
    duration = max(duration, last_note_time + 1.0)

    length = max(1, int(math.ceil(duration / step_seconds)) + 1)
    tap_masks = [0] * length
    hold_start_masks = [0] * length
    hold_end_masks = [0] * length

    for note in notes:
        if not isinstance(note, dict):
            continue
        lane = int(note.get("lane", -1))
        if lane < 0 or lane >= lane_count:
            continue
        start = max(0.0, float(note.get("time", 0.0)))
        end = max(start, float(note.get("end_time", start)))
        start_index = min(length - 1, max(0, int(round(start / step_seconds))))
        if end > start + HOLD_MIN_DURATION:
            end_index = min(length - 1, max(start_index + 1, int(round(end / step_seconds))))
            hold_start_masks[start_index] = set_lane_mask(hold_start_masks[start_index], lane)
            hold_end_masks[end_index] = set_lane_mask(hold_end_masks[end_index], lane)
        else:
            tap_masks[start_index] = set_lane_mask(tap_masks[start_index], lane)

    tokens = [
        make_token(tap_masks[i], hold_start_masks[i], hold_end_masks[i])
        for i in range(length)
    ]
    difficulty = str(meta.get("difficulty", "Unknown"))
    meter = parse_meter(difficulty)
    audio = str(meta.get("audio", ""))
    feature_audio = str(meta.get("generator_input_audio", audio))
    audio_features = default_audio_features(length, False)
    if include_audio_features:
        resolved_audio = resolve_audio_path(feature_audio, project_root)
        if resolved_audio is not None:
            audio_features = extract_audio_features(resolved_audio, step_seconds, length)

    try:
        relative_path = str(path.relative_to(chart_root.parent))
    except ValueError:
        relative_path = str(path)

    return {
        "path": relative_path,
        "title": str(meta.get("title", path.stem)),
        "artist": str(meta.get("artist", "Unknown")),
        "bpm": bpm,
        "duration": duration,
        "difficulty": difficulty,
        "meter": meter,
        "difficulty_bucket": difficulty_bucket(difficulty),
        "lane_count": lane_count,
        "key_mode": f"{lane_count}K",
        "audio": audio,
        "note_objects": len(notes),
        "hold_objects": sum(1 for note in notes if isinstance(note, dict) and "end_time" in note),
        "step_seconds": step_seconds,
        "grid_division": GRID_DIVISION,
        "tokens": tokens,
        **audio_features,
    }


def prepare_dataset(
    charts_dir: Path,
    dataset_path: Path,
    manifest_path: Path,
    min_meter: int = 0,
    include_audio_features: bool = True,
) -> None:
    charts_dir = charts_dir.resolve()
    project_root = guess_project_root(charts_dir)
    rows: list[dict[str, Any]] = []
    manifest: list[dict[str, Any]] = []

    for path in sorted(charts_dir.rglob("*.json")):
        if "generated" in path.relative_to(charts_dir).parts:
            continue
        row = quantize_chart(path, charts_dir, project_root, include_audio_features)
        if row is None:
            continue
        meter = row.get("meter")
        if min_meter > 0 and isinstance(meter, int) and meter < min_meter:
            continue
        rows.append(row)
        manifest.append({
            key: value
            for key, value in row.items()
            if key not in ("tokens", "audio_energy", "audio_onset", "audio_feature_bins")
        })

    write_jsonl(dataset_path, rows)
    write_json(manifest_path, {
        "charts": manifest,
        "min_meter": min_meter,
        "audio_features": include_audio_features,
        "audio_feature_levels": AUDIO_FEATURE_LEVELS,
    })
    print(f"prepared {len(rows)} charts")
    print(f"min meter: {min_meter}")
    print(f"audio features: {sum(1 for row in rows if row.get('audio_features_available'))}/{len(rows)}")
    print(f"dataset: {dataset_path}")
    print(f"manifest: {manifest_path}")


def normalize_counter(counter: Counter[str]) -> dict[str, int]:
    return {key: int(value) for key, value in counter.items()}


def train_markov_model(dataset_path: Path, out_path: Path, order: int) -> None:
    if order < 1:
        raise ValueError("order must be at least 1")

    rows = read_jsonl(dataset_path)
    transitions: dict[str, Counter[str]] = defaultdict(Counter)
    fallback: dict[str, Counter[str]] = defaultdict(Counter)
    profile: dict[str, dict[str, float]] = defaultdict(lambda: {
        "charts": 0.0,
        "tokens": 0.0,
        "active_tokens": 0.0,
        "hold_starts": 0.0,
        "audio_feature_charts": 0.0,
        "audio_energy": 0.0,
        "audio_onset": 0.0,
    })

    for row in rows:
        bucket = str(row["difficulty_bucket"])
        tokens = list(row["tokens"])
        lane_count = int(row.get("lane_count", 4))
        audio_bins = list(row.get("audio_feature_bins", []))
        audio_energy = list(row.get("audio_energy", []))
        audio_onset = list(row.get("audio_onset", []))
        context = [BOS] * order
        profile[bucket]["charts"] += 1.0
        profile[bucket]["tokens"] += float(len(tokens))
        if row.get("audio_features_available"):
            profile[bucket]["audio_feature_charts"] += 1.0

        for index, token in enumerate(tokens):
            tap_mask, hold_start_mask, _hold_end_mask = parse_token(token)
            if tap_mask or hold_start_mask:
                profile[bucket]["active_tokens"] += 1.0
            if hold_start_mask:
                profile[bucket]["hold_starts"] += float(len(mask_lanes(hold_start_mask, lane_count)))

            audio_bin = get_indexed_value(audio_bins, index, "0:0")
            profile[bucket]["audio_energy"] += float(get_indexed_value(audio_energy, index, 0))
            profile[bucket]["audio_onset"] += float(get_indexed_value(audio_onset, index, 0))

            for key in (
                make_transition_key(bucket, context, audio_bin),
                make_transition_key(bucket, context, "*"),
                make_transition_key("*", context, audio_bin),
                make_transition_key("*", context, "*"),
            ):
                transitions[key][token] += 1
            fallback[bucket][token] += 1
            fallback["*"][token] += 1
            context = context[1:] + [token]

    model = {
        "model_type": "conditional_markov",
        "order": order,
        "grid_division": GRID_DIVISION,
        "audio_feature_levels": AUDIO_FEATURE_LEVELS,
        "trained_charts": len(rows),
        "transitions": {key: normalize_counter(value) for key, value in transitions.items()},
        "fallback": {key: normalize_counter(value) for key, value in fallback.items()},
        "profile": make_profile_summary(profile),
    }
    write_json(out_path, model)
    print(f"trained {len(rows)} charts")
    print(f"states: {len(transitions)}")
    print(f"model: {out_path}")


def make_profile_summary(profile: dict[str, dict[str, float]]) -> dict[str, dict[str, float]]:
    summary: dict[str, dict[str, float]] = {}
    for bucket, stats in profile.items():
        tokens = max(1.0, stats["tokens"])
        charts = max(1.0, stats["charts"])
        summary[bucket] = {
            "charts": stats["charts"],
            "active_token_rate": stats["active_tokens"] / tokens,
            "hold_start_rate": stats["hold_starts"] / tokens,
            "audio_feature_chart_rate": stats["audio_feature_charts"] / charts,
            "avg_audio_energy_bin": stats["audio_energy"] / tokens,
            "avg_audio_onset_bin": stats["audio_onset"] / tokens,
        }
    return summary


def get_indexed_value(values: list[Any], index: int, default: Any) -> Any:
    if 0 <= index < len(values):
        return values[index]
    return default


def make_transition_key(bucket: str, context: list[str], audio_bin: str) -> str:
    return bucket + "|" + audio_bin + "|" + "\t".join(context)


def weighted_choice(counter: dict[str, int], rng: random.Random, temperature: float) -> str:
    if not counter:
        return REST_TOKEN
    if temperature <= 0.0:
        return max(counter.items(), key=lambda item: item[1])[0]

    power = 1.0 / max(0.05, temperature)
    items = list(counter.items())
    weights = [float(count) ** power for _token, count in items]
    total = sum(weights)
    target = rng.random() * total
    cursor = 0.0
    for (token, _count), weight in zip(items, weights):
        cursor += weight
        if cursor >= target:
            return token
    return items[-1][0]


def generate_tokens(
    model: dict[str, Any],
    bucket: str,
    length: int,
    seed: int,
    temperature: float,
    audio_bins: list[str] | None = None,
) -> list[str]:
    rng = random.Random(seed)
    order = int(model["order"])
    transitions: dict[str, dict[str, int]] = model["transitions"]
    fallback: dict[str, dict[str, int]] = model["fallback"]
    context = [BOS] * order
    tokens: list[str] = []

    for index in range(length):
        audio_bin = get_indexed_value(audio_bins or [], index, "0:0")
        counter = (
            transitions.get(make_transition_key(bucket, context, audio_bin))
            or transitions.get(make_transition_key(bucket, context, "*"))
            or transitions.get(make_transition_key("*", context, audio_bin))
            or transitions.get(make_transition_key("*", context, "*"))
            or fallback.get(bucket)
            or fallback.get("*")
            or {REST_TOKEN: 1}
        )
        token = weighted_choice(counter, rng, temperature)
        tokens.append(token)
        context = context[1:] + [token]

    return clean_generated_tokens(tokens)


def clean_generated_tokens(tokens: list[str], lane_count: int = MAX_LANE_COUNT) -> list[str]:
    cleaned: list[str] = []
    lane_count = max(1, min(MAX_LANE_COUNT, lane_count))
    active_holds = [False] * lane_count

    for token in tokens:
        tap_mask, hold_start_mask, hold_end_mask = parse_token(token)
        clean_tap = 0
        clean_start = 0
        clean_end = 0

        for lane in range(lane_count):
            bit = 1 << lane
            if hold_end_mask & bit and active_holds[lane]:
                clean_end |= bit
                active_holds[lane] = False

            if hold_start_mask & bit and not active_holds[lane]:
                clean_start |= bit
                active_holds[lane] = True
            elif tap_mask & bit and not active_holds[lane]:
                clean_tap |= bit

        if bin(clean_tap | clean_start).count("1") > 2:
            clean_tap = trim_mask(clean_tap, 2)
            remaining = 2 - bin(clean_tap).count("1")
            clean_start = trim_mask(clean_start, max(0, remaining))

        cleaned.append(make_token(clean_tap, clean_start, clean_end))

    final_index = len(cleaned) - 1
    if final_index >= 0:
        tap_mask, hold_start_mask, hold_end_mask = parse_token(cleaned[final_index])
        for lane, is_active in enumerate(active_holds):
            if is_active:
                hold_end_mask |= 1 << lane
        cleaned[final_index] = make_token(tap_mask, hold_start_mask, hold_end_mask)

    return cleaned


def trim_mask(mask: int, max_lanes: int) -> int:
    result = 0
    for lane in mask_lanes(mask)[:max_lanes]:
        result |= 1 << lane
    return result


def tokens_to_notes(tokens: list[str], step_seconds: float, duration: float, lane_count: int = MAX_LANE_COUNT) -> list[dict[str, Any]]:
    notes: list[dict[str, Any]] = []
    lane_count = max(1, min(MAX_LANE_COUNT, lane_count))
    active_holds: list[dict[str, Any] | None] = [None] * lane_count

    for index, token in enumerate(tokens):
        time = round(index * step_seconds, 3)
        tap_mask, hold_start_mask, hold_end_mask = parse_token(token)

        for lane in mask_lanes(hold_end_mask, lane_count):
            active = active_holds[lane]
            if active is None:
                continue
            end_time = max(float(active["time"]) + HOLD_MIN_DURATION, time)
            active["end_time"] = round(min(duration, end_time), 3)
            active["type"] = "hold"
            notes.append(active)
            active_holds[lane] = None

        for lane in mask_lanes(hold_start_mask, lane_count):
            if active_holds[lane] is not None:
                active = active_holds[lane]
                if active is not None:
                    active["end_time"] = round(max(float(active["time"]) + HOLD_MIN_DURATION, time), 3)
                    active["type"] = "hold"
                    notes.append(active)
            active_holds[lane] = {"time": time, "lane": lane, "type": "hold"}

        for lane in mask_lanes(tap_mask, lane_count):
            if active_holds[lane] is None and time < duration:
                notes.append({"time": time, "lane": lane, "type": "tap"})

    for lane, active in enumerate(active_holds):
        if active is not None:
            fallback_end = min(duration, float(active["time"]) + step_seconds * 2.0)
            active["end_time"] = round(max(float(active["time"]) + HOLD_MIN_DURATION, fallback_end), 3)
            active["lane"] = lane
            active["type"] = "hold"
            notes.append(active)

    notes.sort(key=lambda note: (float(note["time"]), int(note["lane"])))
    return notes


def generate_chart(
    model_path: Path,
    source_chart_path: Path,
    difficulty: str,
    out_path: Path,
    seed: int,
    temperature: float,
    duration_override: float | None,
    include_audio_features: bool = True,
) -> None:
    model = read_json(model_path)
    source = read_json(source_chart_path)
    source_meta = source.get("meta", {})
    project_root = guess_project_root_from_chart(source_chart_path.resolve())
    bpm = float(source_meta.get("bpm", 120.0) or 120.0)
    lane_count = get_chart_lane_count(source_meta, source.get("notes", []))
    duration = float(duration_override or source_meta.get("duration", 0.0) or 0.0)
    if duration <= 0.0:
        duration = max(float(note.get("end_time", note.get("time", 0.0))) for note in source.get("notes", [])) + 1.0
    step_seconds = get_step_seconds(bpm)
    length = max(1, int(math.ceil(duration / step_seconds)) + 1)
    bucket = difficulty_bucket(difficulty)
    audio_features = default_audio_features(length, False)
    if include_audio_features:
        resolved_audio = resolve_audio_path(str(source_meta.get("audio", "")), project_root)
        if resolved_audio is not None:
            audio_features = extract_audio_features(resolved_audio, step_seconds, length)
    tokens = generate_tokens(model, bucket, length, seed, temperature, list(audio_features["audio_feature_bins"]))
    notes = tokens_to_notes(tokens, step_seconds, duration, lane_count)
    hold_count = sum(1 for note in notes if "end_time" in note)

    chart = {
        "meta": {
            "title": str(source_meta.get("title", source_chart_path.stem)),
            "artist": str(source_meta.get("artist", "Unknown")),
            "bpm": int(round(bpm)),
            "duration": round(duration, 3),
            "difficulty": difficulty,
            "lane_count": lane_count,
            "key_mode": f"{lane_count}K",
            "audio": str(source_meta.get("audio", "")),
            "source": "ml_chartgen conditional_markov baseline",
            "generator_model": str(model_path),
            "generator_seed": seed,
            "generator_temperature": temperature,
            "generator_audio_features": bool(audio_features["audio_features_available"]),
            "generator_audio_feature_source": str(audio_features["audio_feature_source"]),
            "hold_count": hold_count,
        },
        "notes": notes,
    }
    write_json(out_path, chart)
    print(f"generated {len(notes)} objects, {hold_count} holds")
    print(f"chart: {out_path}")


def report_dataset(dataset_path: Path, out_path: Path) -> None:
    rows = read_jsonl(dataset_path)
    by_bucket: dict[str, list[dict[str, Any]]] = defaultdict(list)
    by_key_mode = Counter(str(row.get("key_mode", f"{row.get('lane_count', 4)}K")) for row in rows)
    for row in rows:
        by_bucket[str(row["difficulty_bucket"])].append(row)

    lines = [
        "# Dataset Summary",
        "",
        f"Charts: {len(rows)}",
        "Key modes: " + ", ".join(f"{key}={by_key_mode[key]}" for key in sorted(by_key_mode)),
        "",
        "| Bucket | Charts | Avg Meter | Avg Objects | Avg Holds | Avg Active Grid | Audio Features |",
        "| --- | ---: | ---: | ---: | ---: | ---: | ---: |",
    ]
    for bucket in sorted(by_bucket):
        bucket_rows = by_bucket[bucket]
        meters = [float(row["meter"]) for row in bucket_rows if isinstance(row.get("meter"), int)]
        avg_meter = sum(meters) / len(meters) if meters else 0.0
        avg_objects = sum(float(row["note_objects"]) for row in bucket_rows) / len(bucket_rows)
        avg_holds = sum(float(row["hold_objects"]) for row in bucket_rows) / len(bucket_rows)
        audio_count = sum(1 for row in bucket_rows if row.get("audio_features_available"))
        active_rates = []
        for row in bucket_rows:
            tokens = row["tokens"]
            active = sum(1 for token in tokens if parse_token(token)[0] or parse_token(token)[1])
            active_rates.append(active / max(1, len(tokens)))
        avg_active = sum(active_rates) / len(active_rates)
        lines.append(
            f"| {bucket} | {len(bucket_rows)} | {avg_meter:.1f} | {avg_objects:.1f} | "
            f"{avg_holds:.1f} | {avg_active:.3f} | {audio_count}/{len(bucket_rows)} |"
        )

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"report: {out_path}")
