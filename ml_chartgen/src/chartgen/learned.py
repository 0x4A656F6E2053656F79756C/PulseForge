from __future__ import annotations

import math
import random
from collections import defaultdict
from pathlib import Path
from typing import Any

import joblib
import numpy as np
from sklearn.ensemble import RandomForestClassifier
from sklearn.feature_extraction import DictVectorizer
from sklearn.linear_model import SGDClassifier
from sklearn.metrics import accuracy_score, log_loss, roc_auc_score
from sklearn.model_selection import train_test_split

from chartgen.core import (
    AUDIO_FEATURE_LEVELS,
    BOS,
    GRID_DIVISION,
    MAX_LANE_COUNT,
    REST_TOKEN,
    clean_generated_tokens,
    default_audio_features,
    difficulty_bucket,
    extract_audio_features,
    get_chart_lane_count,
    get_indexed_value,
    get_step_seconds,
    guess_project_root_from_chart,
    mask_lanes,
    parse_meter,
    parse_token,
    quantize_chart,
    read_json,
    read_jsonl,
    resolve_audio_path,
    tokens_to_notes,
    write_json,
)


MODEL_VERSION = 3


def safe_parse_token(token: str) -> tuple[int, int, int]:
    if token == BOS:
        return 0, 0, 0
    return parse_token(token)


def active_mask(token: str) -> int:
    tap_mask, hold_start_mask, _hold_end_mask = safe_parse_token(token)
    return tap_mask | hold_start_mask


def active_count(token: str) -> int:
    return len(mask_lanes(active_mask(token)))


def update_open_mask(open_mask: int, token: str) -> int:
    _tap_mask, hold_start_mask, hold_end_mask = safe_parse_token(token)
    open_mask &= ~hold_end_mask
    open_mask |= hold_start_mask
    return open_mask & ((1 << MAX_LANE_COUNT) - 1)


def is_token_compatible(token: str, open_mask: int) -> bool:
    tap_mask, hold_start_mask, hold_end_mask = safe_parse_token(token)
    if hold_end_mask & ~open_mask:
        return False
    if (tap_mask | hold_start_mask) & open_mask:
        return False
    if len(mask_lanes(tap_mask | hold_start_mask)) > 2:
        return False
    return True


def row_audio_value(row: dict[str, Any], name: str, index: int, default: int = 0) -> int:
    values = row.get(name, [])
    value = get_indexed_value(values, index, default) if isinstance(values, list) else default
    try:
        return int(value)
    except (TypeError, ValueError):
        return default


def step_feature(row: dict[str, Any], index: int, context: list[str], open_mask: int) -> dict[str, float]:
    length = max(1, len(row.get("tokens", [])))
    meter = row.get("meter") or parse_meter(str(row.get("difficulty", ""))) or 10
    lane_count = int(row.get("lane_count", 4))
    bucket = str(row.get("difficulty_bucket", difficulty_bucket(str(row.get("difficulty", "")))))
    energy = row_audio_value(row, "audio_energy", index)
    onset = row_audio_value(row, "audio_onset", index)
    audio_bin = f"{energy}:{onset}"

    feature: dict[str, float] = {
        "bias": 1.0,
        "meter": float(meter) / 20.0,
        "song_pos": float(index) / float(length),
        "audio_energy": float(energy) / max(1, AUDIO_FEATURE_LEVELS - 1),
        "audio_onset": float(onset) / max(1, AUDIO_FEATURE_LEVELS - 1),
        "recent_active": sum(active_count(token) for token in context) / max(1, len(context) * 2),
        "open_lanes": len(mask_lanes(open_mask, lane_count)) / max(1, lane_count),
        "lane_count": float(lane_count) / float(MAX_LANE_COUNT),
        f"key_mode={lane_count}K": 1.0,
        f"bucket={bucket}": 1.0,
        f"phase16={index % 16}": 1.0,
        f"beat_phase={index % GRID_DIVISION}": 1.0,
        f"audio_bin={audio_bin}": 1.0,
        f"open_mask={open_mask}": 1.0,
    }
    for offset, token in enumerate(reversed(context), start=1):
        feature[f"prev{offset}={token}"] = 1.0
    return feature


def make_token_dataset(rows: list[dict[str, Any]], order: int) -> tuple[list[dict[str, float]], list[str]]:
    features: list[dict[str, float]] = []
    labels: list[str] = []
    for row in rows:
        context = [BOS] * order
        open_mask = 0
        for index, token in enumerate(row["tokens"]):
            features.append(step_feature(row, index, context, open_mask))
            labels.append(str(token))
            open_mask = update_open_mask(open_mask, str(token))
            context = context[1:] + [str(token)]
    return features, labels


def profile_rows(rows: list[dict[str, Any]]) -> dict[str, dict[str, float]]:
    profile: dict[str, dict[str, float]] = {}
    grouped: dict[str, list[dict[str, Any]]] = {}
    for row in rows:
        grouped.setdefault(str(row["difficulty_bucket"]), []).append(row)

    for bucket, bucket_rows in grouped.items():
        tokens = [token for row in bucket_rows for token in row["tokens"]]
        active = [token for token in tokens if active_mask(str(token))]
        holds = [token for token in tokens if safe_parse_token(str(token))[1]]
        profile[bucket] = {
            "charts": float(len(bucket_rows)),
            "active_token_rate": len(active) / max(1, len(tokens)),
            "hold_start_rate": len(holds) / max(1, len(tokens)),
        }
    return profile


def topk_accuracy(classes: np.ndarray, probabilities: np.ndarray, y_true: list[str], k: int) -> float:
    lookup = {label: index for index, label in enumerate(classes)}
    hits = 0
    for row_index, label in enumerate(y_true):
        if label not in lookup:
            continue
        top = np.argpartition(probabilities[row_index], -k)[-k:]
        if lookup[label] in top:
            hits += 1
    return hits / max(1, len(y_true))


def train_learned_token_model(
    dataset_path: Path,
    out_path: Path,
    report_path: Path,
    order: int,
    epochs: int,
    seed: int,
) -> None:
    rows = read_jsonl(dataset_path)
    if not rows:
        raise ValueError("dataset is empty")

    features, labels = make_token_dataset(rows, order)
    x_train, x_valid, y_train, y_valid = train_test_split(
        features,
        labels,
        test_size=0.18,
        random_state=seed,
        shuffle=True,
    )

    vectorizer = DictVectorizer(dtype=np.float32)
    x_train_matrix = vectorizer.fit_transform(x_train)
    x_valid_matrix = vectorizer.transform(x_valid)

    classifier = SGDClassifier(
        loss="log_loss",
        penalty="elasticnet",
        alpha=0.00012,
        l1_ratio=0.04,
        max_iter=epochs,
        tol=1e-4,
        random_state=seed,
        n_jobs=-1,
    )
    classifier.fit(x_train_matrix, y_train)

    valid_probabilities = classifier.predict_proba(x_valid_matrix)
    valid_prediction = classifier.classes_[np.argmax(valid_probabilities, axis=1)]
    valid_loss = log_loss(y_valid, valid_probabilities, labels=list(classifier.classes_))
    accuracy = accuracy_score(y_valid, valid_prediction)
    top3 = topk_accuracy(classifier.classes_, valid_probabilities, y_valid, 3)
    top5 = topk_accuracy(classifier.classes_, valid_probabilities, y_valid, 5)

    model = {
        "model_type": "learned_token_sgd",
        "model_version": MODEL_VERSION,
        "order": order,
        "grid_division": GRID_DIVISION,
        "audio_feature_levels": AUDIO_FEATURE_LEVELS,
        "trained_charts": len(rows),
        "trained_tokens": len(labels),
        "profile": profile_rows(rows),
        "vectorizer": vectorizer,
        "classifier": classifier,
    }
    out_path.parent.mkdir(parents=True, exist_ok=True)
    joblib.dump(model, out_path)

    lines = [
        "# Learned Token Model Report",
        "",
        f"Model: `learned_token_sgd`",
        f"Charts: {len(rows)}",
        f"Tokens: {len(labels)}",
        f"Unique target tokens: {len(set(labels))}",
        f"Context order: {order}",
        f"Epochs: {epochs}",
        "",
        "| Split | Samples | Log Loss | Accuracy | Top-3 | Top-5 |",
        "| --- | ---: | ---: | ---: | ---: | ---: |",
        f"| validation | {len(y_valid)} | {valid_loss:.4f} | {accuracy:.3f} | {top3:.3f} | {top5:.3f} |",
        "",
        "## Bucket Profile",
        "",
        "| Bucket | Charts | Active Token Rate | Hold Start Rate |",
        "| --- | ---: | ---: | ---: |",
    ]
    for bucket, stats in sorted(model["profile"].items()):
        lines.append(
            f"| {bucket} | {stats['charts']:.0f} | "
            f"{stats['active_token_rate']:.3f} | {stats['hold_start_rate']:.3f} |"
        )
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text("\n".join(lines) + "\n", encoding="utf-8")

    print(f"trained learned token model on {len(rows)} charts / {len(labels)} tokens")
    print(f"validation log_loss={valid_loss:.4f} accuracy={accuracy:.3f} top3={top3:.3f}")
    print(f"model: {out_path}")
    print(f"report: {report_path}")


def sample_from_probabilities(
    classes: np.ndarray,
    probabilities: np.ndarray,
    rng: random.Random,
    temperature: float,
    top_k: int,
) -> str:
    probabilities = np.asarray(probabilities, dtype=np.float64)
    if top_k > 0 and top_k < probabilities.shape[0]:
        keep = np.argpartition(probabilities, -top_k)[-top_k:]
        masked = np.zeros_like(probabilities)
        masked[keep] = probabilities[keep]
        probabilities = masked

    if temperature <= 0.0:
        return str(classes[int(np.argmax(probabilities))])

    probabilities = np.power(np.maximum(probabilities, 1e-12), 1.0 / max(0.05, temperature))
    total = float(probabilities.sum())
    if total <= 0.0:
        return REST_TOKEN
    probabilities = probabilities / total
    target = rng.random()
    cursor = 0.0
    for label, probability in zip(classes, probabilities):
        cursor += float(probability)
        if cursor >= target:
            return str(label)
    return str(classes[-1])


def adjust_generation_probabilities(
    classes: np.ndarray,
    probabilities: np.ndarray,
    bucket: str,
    profile: dict[str, dict[str, float]],
    active_so_far: int,
    index: int,
    energy: int,
    onset: int,
    open_mask: int,
    hold_so_far: int = 0,
) -> np.ndarray:
    adjusted = np.asarray(probabilities, dtype=np.float64).copy()
    bucket_profile = profile.get(bucket, profile.get("hard", {}))
    target_active = bucket_profile.get("active_token_rate", 0.32)
    target_hold = bucket_profile.get("hold_start_rate", 0.035)
    current_active = active_so_far / max(1, index)
    current_hold = hold_so_far / max(1, index)

    for class_index, token in enumerate(classes):
        token_text = str(token)
        is_active = bool(active_mask(token_text))
        if not is_token_compatible(token_text, open_mask):
            adjusted[class_index] = 0.0
            continue
        tap_mask, hold_start_mask, _hold_end_mask = safe_parse_token(token_text)
        if is_active and current_active < target_active * 0.85:
            adjusted[class_index] *= 1.08
        if is_active and current_active > target_active * 1.05:
            adjusted[class_index] *= 0.45
        if token_text == REST_TOKEN and current_active > target_active * 1.1:
            adjusted[class_index] *= 1.75
        if token_text == REST_TOKEN and current_active < target_active * 0.8:
            adjusted[class_index] *= 0.85
        if hold_start_mask:
            if target_hold <= 0.006:
                adjusted[class_index] *= 0.72
            elif current_hold < target_hold * 0.65:
                adjusted[class_index] *= 1.85
            elif current_hold < target_hold * 0.9:
                adjusted[class_index] *= 1.28
            elif current_hold > target_hold * 1.35:
                adjusted[class_index] *= 0.48
            else:
                adjusted[class_index] *= 0.92
        if tap_mask and not hold_start_mask:
            if target_hold > 0.015 and current_hold < target_hold * 0.65:
                adjusted[class_index] *= 0.92
            adjusted[class_index] *= 1.05
        if is_active and onset >= 2:
            adjusted[class_index] *= 1.08 + 0.08 * onset
        if token_text == REST_TOKEN and energy == 0 and onset == 0:
            adjusted[class_index] *= 1.12

    if adjusted.sum() <= 0.0:
        return np.asarray(probabilities, dtype=np.float64)
    return adjusted / adjusted.sum()


def generate_learned_chart(
    model_path: Path,
    source_chart_path: Path,
    difficulty: str,
    out_path: Path,
    seed: int,
    temperature: float,
    duration_override: float | None,
    top_k: int,
) -> None:
    model = joblib.load(model_path)
    vectorizer: DictVectorizer = model["vectorizer"]
    classifier: SGDClassifier = model["classifier"]
    order = int(model["order"])
    rng = random.Random(seed)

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
    audio_features = default_audio_features(length, False)
    resolved_audio = resolve_audio_path(str(source_meta.get("audio", "")), project_root)
    if resolved_audio is not None:
        audio_features = extract_audio_features(resolved_audio, step_seconds, length)

    row = {
        "tokens": [REST_TOKEN] * length,
        "difficulty": difficulty,
        "difficulty_bucket": difficulty_bucket(difficulty),
        "meter": parse_meter(difficulty) or parse_meter(str(source_meta.get("difficulty", ""))) or 10,
        "lane_count": lane_count,
        "key_mode": f"{lane_count}K",
        "audio_energy": audio_features["audio_energy"],
        "audio_onset": audio_features["audio_onset"],
        "audio_feature_bins": audio_features["audio_feature_bins"],
    }
    bucket = str(row["difficulty_bucket"])
    context = [BOS] * order
    open_mask = 0
    active_so_far = 0
    hold_so_far = 0
    tokens: list[str] = []

    for index in range(length):
        feature = step_feature(row, index, context, open_mask)
        matrix = vectorizer.transform([feature])
        probabilities = classifier.predict_proba(matrix)[0]
        energy = row_audio_value(row, "audio_energy", index)
        onset = row_audio_value(row, "audio_onset", index)
        probabilities = adjust_generation_probabilities(
            classifier.classes_,
            probabilities,
            bucket,
            model["profile"],
            active_so_far,
            index,
            energy,
            onset,
            open_mask,
            hold_so_far,
        )
        token = sample_from_probabilities(classifier.classes_, probabilities, rng, temperature, top_k)
        tokens.append(token)
        if active_mask(token):
            active_so_far += 1
        if safe_parse_token(token)[1]:
            hold_so_far += 1
        open_mask = update_open_mask(open_mask, token)
        context = context[1:] + [token]

    tokens = clean_generated_tokens(tokens, lane_count)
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
            "source": "ml_chartgen learned_token_sgd",
            "generator_model": str(model_path),
            "generator_seed": seed,
            "generator_temperature": temperature,
            "generator_top_k": top_k,
            "generator_audio_features": bool(audio_features["audio_features_available"]),
            "generator_audio_feature_source": str(audio_features["audio_feature_source"]),
            "hold_count": hold_count,
        },
        "notes": notes,
    }
    write_json(out_path, chart)
    print(f"generated {len(notes)} objects, {hold_count} holds")
    print(f"chart: {out_path}")


def lane_permute_token(token: str, lane_map: list[int]) -> str:
    tap_mask, hold_start_mask, hold_end_mask = safe_parse_token(token)

    def permute(mask: int) -> int:
        result = 0
        for source_lane, target_lane in enumerate(lane_map):
            if mask & (1 << source_lane):
                result |= 1 << target_lane
        return result

    return f"{permute(tap_mask)}:{permute(hold_start_mask)}:{permute(hold_end_mask)}"


def make_negative_tokens(row: dict[str, Any], mode: str, rng: random.Random) -> list[str]:
    tokens = [str(token) for token in row["tokens"]]
    lane_count = int(row.get("lane_count", 4))
    active_pool = [token for token in tokens if token != REST_TOKEN]
    if mode == "shuffle":
        active = active_pool[:]
        rng.shuffle(active)
        output = [REST_TOKEN] * len(tokens)
        positions = [index for index, token in enumerate(tokens) if token != REST_TOKEN]
        rng.shuffle(positions)
        for index, token in zip(positions, active):
            output[index] = token
        return clean_generated_tokens(output, lane_count)
    if mode == "uniform":
        output = [REST_TOKEN] * len(tokens)
        if active_pool:
            positions = rng.sample(range(len(tokens)), min(len(active_pool), len(tokens)))
            shuffled = active_pool[:]
            rng.shuffle(shuffled)
            for index, token in zip(positions, shuffled):
                output[index] = token
        return clean_generated_tokens(output, lane_count)
    if mode == "desync":
        shift = rng.randint(16, 96)
        return tokens[shift:] + tokens[:shift]
    if mode == "micro_desync":
        shift = rng.choice([-9, -7, -5, -3, 3, 5, 7, 9])
        return clean_generated_tokens(tokens[shift:] + tokens[:shift], lane_count)
    if mode == "beat_desync":
        shift = rng.choice([-16, -12, -8, -4, 4, 8, 12, 16])
        return clean_generated_tokens(tokens[shift:] + tokens[:shift], lane_count)
    if mode == "section_shuffle":
        chunk_size = rng.choice([32, 48, 64, 96])
        chunks = [tokens[index:index + chunk_size] for index in range(0, len(tokens), chunk_size)]
        if len(chunks) > 2:
            middle = chunks[1:-1]
            rng.shuffle(middle)
            chunks = [chunks[0]] + middle + [chunks[-1]]
        return clean_generated_tokens([token for chunk in chunks for token in chunk], lane_count)
    if mode == "off_onset":
        output = [REST_TOKEN] * len(tokens)
        if active_pool:
            onset = [int(value) for value in row.get("audio_onset", [0] * len(tokens))]
            if len(onset) < len(tokens):
                onset += [0] * (len(tokens) - len(onset))
            low_positions = [index for index, value in enumerate(onset[:len(tokens)]) if value <= 1]
            if len(low_positions) < len(active_pool):
                low_positions = list(range(len(tokens)))
            positions = rng.sample(low_positions, min(len(active_pool), len(low_positions)))
            positions.sort()
            shuffled = active_pool[:]
            rng.shuffle(shuffled)
            for index, token in zip(positions, shuffled):
                output[index] = token
        return clean_generated_tokens(output, lane_count)
    if mode == "thin":
        output = []
        for token in tokens:
            if token != REST_TOKEN and rng.random() < 0.38:
                output.append(REST_TOKEN)
            else:
                output.append(token)
        return clean_generated_tokens(output, lane_count)
    if mode == "dense_noise":
        active_pool = [token for token in tokens if active_mask(token)]
        output = tokens[:]
        if active_pool:
            for index, token in enumerate(output):
                if token == REST_TOKEN and rng.random() < 0.07:
                    output[index] = rng.choice(active_pool)
        return clean_generated_tokens(output, lane_count)
    if mode == "burst":
        output = [REST_TOKEN] * len(tokens)
        if active_pool:
            start = rng.randint(0, max(0, len(tokens) - len(active_pool) - 1))
            for offset, token in enumerate(active_pool):
                index = min(len(output) - 1, start + offset + rng.randint(0, 2))
                output[index] = token
        return clean_generated_tokens(output, lane_count)
    if mode == "overhold":
        output = tokens[:]
        for index, token in enumerate(tokens[:-8]):
            tap_mask, hold_start_mask, _hold_end_mask = safe_parse_token(token)
            if tap_mask and not hold_start_mask and rng.random() < 0.32:
                lane = rng.choice(mask_lanes(tap_mask, lane_count))
                bit = 1 << lane
                output[index] = f"{tap_mask & ~bit}:{bit}:0"
                end_index = min(len(output) - 1, index + rng.randint(4, 16))
                end_tap, end_start, end_end = safe_parse_token(output[end_index])
                output[end_index] = f"{end_tap}:{end_start}:{end_end | bit}"
        return clean_generated_tokens(output, lane_count)
    if mode == "lane_noise":
        lane_map = list(range(lane_count))
        rng.shuffle(lane_map)
        return clean_generated_tokens([lane_permute_token(token, lane_map) for token in tokens], lane_count)
    return tokens


def mean_or_zero(values: list[float]) -> float:
    return float(sum(values) / len(values)) if values else 0.0


def correlation_or_zero(left: list[float] | np.ndarray, right: list[float] | np.ndarray) -> float:
    left_array = np.asarray(left, dtype=np.float32)
    right_array = np.asarray(right, dtype=np.float32)
    if left_array.size < 2 or right_array.size < 2:
        return 0.0
    size = min(left_array.size, right_array.size)
    left_array = left_array[:size]
    right_array = right_array[:size]
    if left_array.std() <= 1e-6 or right_array.std() <= 1e-6:
        return 0.0
    return float(np.corrcoef(left_array, right_array)[0, 1])


def local_max(values: list[int], index: int, radius: int) -> int:
    left = max(0, index - radius)
    right = min(len(values), index + radius + 1)
    return max(values[left:right]) if right > left else 0


def nearest_distance_score(source_positions: list[int], target_positions: list[int], radius: int) -> float:
    if not source_positions or not target_positions:
        return 0.0
    targets = sorted(target_positions)
    target_index = 0
    scores = []
    for position in source_positions:
        while target_index + 1 < len(targets) and targets[target_index + 1] <= position:
            target_index += 1
        distance = abs(position - targets[target_index])
        if target_index + 1 < len(targets):
            distance = min(distance, abs(position - targets[target_index + 1]))
        if distance <= radius:
            scores.append(1.0 - distance / max(1.0, float(radius + 1)))
        else:
            scores.append(0.0)
    return mean_or_zero(scores)


def window_means(values: list[float], window_size: int) -> list[float]:
    if not values:
        return []
    return [
        mean_or_zero([float(value) for value in values[index:index + window_size]])
        for index in range(0, len(values), window_size)
    ]


def chart_feature(row: dict[str, Any], tokens_override: list[str] | None = None) -> dict[str, float]:
    tokens = [str(token) for token in (tokens_override or row["tokens"])]
    length = max(1, len(tokens))
    duration = float(row.get("duration", 0.0) or 0.0)
    meter = float(row.get("meter") or parse_meter(str(row.get("difficulty", ""))) or 10)
    energy = [int(value) for value in row.get("audio_energy", [0] * length)]
    onset = [int(value) for value in row.get("audio_onset", [0] * length)]
    lane_count = max(1, min(MAX_LANE_COUNT, int(row.get("lane_count", 4))))
    if len(energy) < length:
        energy += [0] * (length - len(energy))
    if len(onset) < length:
        onset += [0] * (length - len(onset))

    active_positions: list[int] = []
    chord_sizes: list[int] = []
    hold_starts = 0
    hold_ends = 0
    lane_hits = [0] * lane_count
    phase_hits = [0] * 16

    for index, token in enumerate(tokens):
        tap_mask, hold_start_mask, hold_end_mask = safe_parse_token(token)
        activity = tap_mask | hold_start_mask
        size = len(mask_lanes(activity, lane_count))
        if size:
            active_positions.append(index)
            chord_sizes.append(size)
            phase_hits[index % 16] += 1
            for lane in mask_lanes(activity, lane_count):
                lane_hits[lane] += 1
        hold_starts += len(mask_lanes(hold_start_mask, lane_count))
        hold_ends += len(mask_lanes(hold_end_mask, lane_count))

    active_count_value = len(active_positions)
    gaps = [right - left for left, right in zip(active_positions, active_positions[1:])]
    stream_runs: list[int] = []
    run = 0
    previous = -999
    for index in active_positions:
        if index - previous <= 2:
            run += 1
        else:
            if run:
                stream_runs.append(run)
            run = 1
        previous = index
    if run:
        stream_runs.append(run)

    lane_total = max(1, sum(lane_hits))
    lane_distribution = [hits / lane_total for hits in lane_hits]
    lane_entropy = -sum(value * math.log(value + 1e-9) for value in lane_distribution)
    phase_total = max(1, sum(phase_hits))
    phase_distribution = [hits / phase_total for hits in phase_hits]
    phase_entropy = -sum(value * math.log(value + 1e-9) for value in phase_distribution)
    active_energy = [energy[index] for index in active_positions if index < len(energy)]
    rest_energy = [energy[index] for index, token in enumerate(tokens) if not active_mask(token) and index < len(energy)]
    active_onset = [onset[index] for index in active_positions if index < len(onset)]
    rest_onset = [onset[index] for index, token in enumerate(tokens) if not active_mask(token) and index < len(onset)]
    activity_vector = np.asarray([1.0 if active_mask(token) else 0.0 for token in tokens], dtype=np.float32)
    energy_vector = np.asarray(energy[:length], dtype=np.float32)
    onset_vector = np.asarray(onset[:length], dtype=np.float32)
    energy_corr = correlation_or_zero(activity_vector, energy_vector)
    onset_corr = correlation_or_zero(activity_vector, onset_vector)
    high_onset_positions = [index for index, value in enumerate(onset[:length]) if value >= 2]
    strong_onset_positions = [index for index, value in enumerate(onset[:length]) if value >= 3]
    high_energy_positions = [index for index, value in enumerate(energy[:length]) if value >= 2]
    active_local_onset = [local_max(onset, index, 1) for index in active_positions if index < len(onset)]
    active_local_energy = [local_max(energy, index, 1) for index in active_positions if index < len(energy)]
    active_onset_peak_rate = sum(1 for value in active_local_onset if value >= 2) / max(1, active_count_value)
    active_strong_onset_peak_rate = sum(1 for value in active_local_onset if value >= 3) / max(1, active_count_value)
    high_onset_capture_rate = sum(
        1 for index in high_onset_positions
        if index > 0 and bool(active_mask(tokens[index - 1]))
        or bool(active_mask(tokens[index]))
        or index + 1 < length and bool(active_mask(tokens[index + 1]))
    ) / max(1, len(high_onset_positions))
    strong_onset_capture_rate = sum(
        1 for index in strong_onset_positions
        if index > 0 and bool(active_mask(tokens[index - 1]))
        or bool(active_mask(tokens[index]))
        or index + 1 < length and bool(active_mask(tokens[index + 1]))
    ) / max(1, len(strong_onset_positions))
    active_to_onset_distance_score = nearest_distance_score(active_positions, high_onset_positions, 4)
    onset_to_active_distance_score = nearest_distance_score(high_onset_positions, active_positions, 4)
    activity_values = [1.0 if active_mask(token) else 0.0 for token in tokens]
    window_size = max(16, GRID_DIVISION * 8)
    window_activity = window_means(activity_values, window_size)
    window_energy = window_means([float(value) for value in energy[:length]], window_size)
    window_onset = window_means([float(value) for value in onset[:length]], window_size)
    window_activity_energy_corr = correlation_or_zero(window_activity, window_energy)
    window_activity_onset_corr = correlation_or_zero(window_activity, window_onset)
    window_activity_delta = np.diff(np.asarray(window_activity, dtype=np.float32), prepend=window_activity[0] if window_activity else 0.0)
    window_energy_delta = np.diff(np.asarray(window_energy, dtype=np.float32), prepend=window_energy[0] if window_energy else 0.0)
    window_onset_delta = np.diff(np.asarray(window_onset, dtype=np.float32), prepend=window_onset[0] if window_onset else 0.0)
    window_activity_energy_change_corr = correlation_or_zero(window_activity_delta, window_energy_delta)
    window_activity_onset_change_corr = correlation_or_zero(window_activity_delta, window_onset_delta)
    low_energy_positions = [index for index, value in enumerate(energy[:length]) if value <= 1]
    low_onset_positions = [index for index, value in enumerate(onset[:length]) if value <= 0]
    silence_activity_rate = sum(1 for index in low_energy_positions if active_mask(tokens[index])) / max(1, len(low_energy_positions))
    quiet_onset_activity_rate = sum(1 for index in low_onset_positions if active_mask(tokens[index])) / max(1, len(low_onset_positions))
    high_energy_activity_rate = sum(1 for index in high_energy_positions if active_mask(tokens[index])) / max(1, len(high_energy_positions))

    feature: dict[str, float] = {
        "meter": meter / 20.0,
        "duration": duration / 240.0,
        "bpm": float(row.get("bpm", 120.0) or 120.0) / 240.0,
        "lane_count": float(lane_count) / float(MAX_LANE_COUNT),
        "active_rate": active_count_value / length,
        "object_density": float(row.get("note_objects", active_count_value)) / max(1.0, duration),
        "hold_start_rate": hold_starts / length,
        "hold_balance": min(hold_starts, hold_ends) / max(1, max(hold_starts, hold_ends)),
        "jump_rate": sum(1 for size in chord_sizes if size >= 2) / max(1, active_count_value),
        "avg_chord_size": mean_or_zero([float(size) for size in chord_sizes]),
        "avg_gap": mean_or_zero([float(gap) for gap in gaps]) / 16.0,
        "gap_std": float(np.std(gaps)) / 16.0 if gaps else 0.0,
        "max_stream_run": (max(stream_runs) if stream_runs else 0) / 64.0,
        "avg_stream_run": mean_or_zero([float(run) for run in stream_runs]) / 32.0,
        "lane_entropy": lane_entropy / math.log(max(2.0, float(lane_count))),
        "phase_entropy": phase_entropy / math.log(16.0),
        "audio_active_energy": mean_or_zero([float(value) for value in active_energy]) / max(1, AUDIO_FEATURE_LEVELS - 1),
        "audio_rest_energy": mean_or_zero([float(value) for value in rest_energy]) / max(1, AUDIO_FEATURE_LEVELS - 1),
        "audio_active_onset": mean_or_zero([float(value) for value in active_onset]) / max(1, AUDIO_FEATURE_LEVELS - 1),
        "audio_rest_onset": mean_or_zero([float(value) for value in rest_onset]) / max(1, AUDIO_FEATURE_LEVELS - 1),
        "audio_energy_lift": (mean_or_zero([float(value) for value in active_energy]) - mean_or_zero([float(value) for value in rest_energy])) / max(1, AUDIO_FEATURE_LEVELS - 1),
        "audio_onset_lift": (mean_or_zero([float(value) for value in active_onset]) - mean_or_zero([float(value) for value in rest_onset])) / max(1, AUDIO_FEATURE_LEVELS - 1),
        "audio_energy_corr": energy_corr,
        "audio_onset_corr": onset_corr,
        "high_onset_active_rate": sum(1 for index in active_positions if index < len(onset) and onset[index] >= 2) / max(1, active_count_value),
        "active_onset_peak_rate": active_onset_peak_rate,
        "active_strong_onset_peak_rate": active_strong_onset_peak_rate,
        "active_local_onset": mean_or_zero([float(value) for value in active_local_onset]) / max(1, AUDIO_FEATURE_LEVELS - 1),
        "active_local_energy": mean_or_zero([float(value) for value in active_local_energy]) / max(1, AUDIO_FEATURE_LEVELS - 1),
        "high_onset_capture_rate": high_onset_capture_rate,
        "strong_onset_capture_rate": strong_onset_capture_rate,
        "active_to_onset_distance_score": active_to_onset_distance_score,
        "onset_to_active_distance_score": onset_to_active_distance_score,
        "window_activity_energy_corr": window_activity_energy_corr,
        "window_activity_onset_corr": window_activity_onset_corr,
        "window_activity_energy_change_corr": window_activity_energy_change_corr,
        "window_activity_onset_change_corr": window_activity_onset_change_corr,
        "silence_activity_rate": silence_activity_rate,
        "quiet_onset_activity_rate": quiet_onset_activity_rate,
        "high_energy_activity_rate": high_energy_activity_rate,
        "high_energy_activity_lift": high_energy_activity_rate - silence_activity_rate,
        "audio_features_available": 1.0 if bool(row.get("audio_features_available", False)) else 0.0,
        f"key_mode={lane_count}K": 1.0,
        f"bucket={row.get('difficulty_bucket', 'unknown')}": 1.0,
    }
    for lane in range(MAX_LANE_COUNT):
        feature[f"lane{lane}_rate"] = lane_distribution[lane] if lane < lane_count else 0.0
    for phase, value in enumerate(phase_hits):
        feature[f"phase{phase}_rate"] = value / max(1, active_count_value)
    return feature


def infer_bucket_from_feature(feature: dict[str, float]) -> str:
    for key, value in feature.items():
        if key.startswith("bucket=") and value:
            return key.split("=", 1)[1]
    return "global"


def build_profile_stats(positive_features: list[dict[str, float]]) -> dict[str, Any]:
    grouped: dict[str, list[dict[str, float]]] = defaultdict(list)
    for feature in positive_features:
        grouped[infer_bucket_from_feature(feature)].append(feature)
        grouped["global"].append(feature)

    stats: dict[str, Any] = {}
    for bucket, features in grouped.items():
        keys = sorted({key for feature in features for key in feature if not key.startswith("bucket=")})
        means: dict[str, float] = {}
        stds: dict[str, float] = {}
        for key in keys:
            values = [float(feature.get(key, 0.0)) for feature in features]
            mean = sum(values) / max(1, len(values))
            variance = sum((value - mean) ** 2 for value in values) / max(1, len(values))
            means[key] = mean
            stds[key] = math.sqrt(variance) + 1e-4
        stats[bucket] = {"keys": keys, "means": means, "stds": stds}
    return stats


def profile_similarity(feature: dict[str, float], profile_stats: dict[str, Any]) -> float:
    bucket = infer_bucket_from_feature(feature)
    stats = profile_stats.get(bucket) or profile_stats.get("global")
    if not stats:
        return 0.5
    distances = []
    for key in stats["keys"]:
        z_score = abs((float(feature.get(key, 0.0)) - stats["means"][key]) / stats["stds"][key])
        distances.append(min(z_score, 4.0) ** 2)
    mean_distance = sum(distances) / max(1, len(distances))
    return math.exp(-0.35 * mean_distance)


def train_reward_model(
    dataset_path: Path,
    out_path: Path,
    report_path: Path,
    seed: int,
    extra_negative_charts: list[Path] | None = None,
) -> None:
    rows = read_jsonl(dataset_path)
    if not rows:
        raise ValueError("dataset is empty")

    rng = random.Random(seed)
    features: list[dict[str, float]] = []
    labels: list[int] = []
    key_mode_counts: dict[str, int] = defaultdict(int)
    for row in rows:
        key_mode_counts[str(row.get("key_mode", f"{row.get('lane_count', 4)}K"))] += 1
    positive_features = [chart_feature(row) for row in rows]
    profile_stats = build_profile_stats(positive_features)
    modes = [
        "uniform",
        "desync",
        "micro_desync",
        "beat_desync",
        "section_shuffle",
        "off_onset",
        "thin",
        "dense_noise",
        "burst",
        "overhold",
        "lane_noise",
    ]
    for row, positive_feature in zip(rows, positive_features):
        features.append(positive_feature)
        labels.append(1)
        for mode in modes:
            features.append(chart_feature(row, make_negative_tokens(row, mode, rng)))
            labels.append(0)

    extra_count = 0
    for chart_path in extra_negative_charts or []:
        if not chart_path.exists():
            continue
        try:
            features.append(chart_feature(make_dataset_row_from_chart(chart_path)))
            labels.append(0)
            extra_count += 1
        except Exception as exc:
            print(f"skip extra negative {chart_path}: {exc}")

    x_train, x_valid, y_train, y_valid = train_test_split(
        features,
        labels,
        test_size=0.25,
        random_state=seed,
        shuffle=True,
        stratify=labels,
    )
    vectorizer = DictVectorizer(dtype=np.float32)
    x_train_matrix = vectorizer.fit_transform(x_train)
    x_valid_matrix = vectorizer.transform(x_valid)
    classifier = RandomForestClassifier(
        n_estimators=240,
        max_depth=9,
        min_samples_leaf=2,
        class_weight="balanced",
        random_state=seed,
        n_jobs=-1,
    )
    classifier.fit(x_train_matrix, y_train)
    probabilities = classifier.predict_proba(x_valid_matrix)[:, 1]
    profile_probabilities = np.asarray([profile_similarity(feature, profile_stats) for feature in x_valid])
    blend_weight = 0.7
    blended_probabilities = probabilities * blend_weight + profile_probabilities * (1.0 - blend_weight)
    predictions = (probabilities >= 0.5).astype(int)
    blended_predictions = (blended_probabilities >= 0.5).astype(int)
    accuracy = accuracy_score(y_valid, predictions)
    auc = roc_auc_score(y_valid, probabilities)
    profile_auc = roc_auc_score(y_valid, profile_probabilities)
    blended_accuracy = accuracy_score(y_valid, blended_predictions)
    blended_auc = roc_auc_score(y_valid, blended_probabilities)

    model = {
        "model_type": "human_likeness_reward_rf",
        "model_version": MODEL_VERSION,
        "trained_charts": len(rows),
        "negative_modes": modes,
        "profile_stats": profile_stats,
        "blend_weight": blend_weight,
        "vectorizer": vectorizer,
        "classifier": classifier,
    }
    out_path.parent.mkdir(parents=True, exist_ok=True)
    joblib.dump(model, out_path)

    importances = classifier.feature_importances_
    feature_names = vectorizer.get_feature_names_out()
    top = sorted(zip(feature_names, importances), key=lambda item: item[1], reverse=True)[:12]
    lines = [
        "# Reward Model Report",
        "",
        f"Model: `human_likeness_reward_rf`",
        f"Positive charts: {len(rows)}",
        "Key modes: " + ", ".join(f"{key}={key_mode_counts[key]}" for key in sorted(key_mode_counts)),
        f"Negative examples: {len(rows) * len(modes)}",
        f"Generated negative examples: {extra_count}",
        f"Validation classifier accuracy: {accuracy:.3f}",
        f"Validation classifier ROC-AUC: {auc:.3f}",
        f"Validation profile ROC-AUC: {profile_auc:.3f}",
        f"Validation blended accuracy: {blended_accuracy:.3f}",
        f"Validation blended ROC-AUC: {blended_auc:.3f}",
        "",
        "The exported score blends discriminator probability with bucket-level human profile similarity.",
        "",
        "## Top Features",
        "",
        "| Feature | Importance |",
        "| --- | ---: |",
    ]
    for name, importance in top:
        lines.append(f"| `{name}` | {importance:.4f} |")
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text("\n".join(lines) + "\n", encoding="utf-8")

    print(f"trained reward model with {len(rows)} positives, {len(rows) * len(modes)} synthetic negatives, {extra_count} generated negatives")
    print(f"validation classifier_auc={auc:.3f} blended_auc={blended_auc:.3f}")
    print(f"model: {out_path}")
    print(f"report: {report_path}")


def make_dataset_row_from_chart(chart_path: Path) -> dict[str, Any]:
    chart_path = chart_path.resolve()
    project_root = guess_project_root_from_chart(chart_path)
    chart_root = project_root / "data" / "charts"
    row = quantize_chart(chart_path, chart_root, project_root, include_audio_features=True)
    if row is None:
        raise ValueError(f"could not quantize chart: {chart_path}")
    return row


def score_chart_with_reward(model_path: Path, chart_path: Path) -> float:
    model = joblib.load(model_path)
    row = make_dataset_row_from_chart(chart_path)
    features = chart_feature(row)
    matrix = model["vectorizer"].transform([features])
    classifier_score = float(model["classifier"].predict_proba(matrix)[0, 1])
    profile_score = profile_similarity(features, model.get("profile_stats", {}))
    blend_weight = float(model.get("blend_weight", 1.0))
    score = classifier_score * blend_weight + profile_score * (1.0 - blend_weight)
    print(f"human_likeness_score={score:.3f}")
    print(f"classifier_score={classifier_score:.3f} profile_similarity={profile_score:.3f}")
    print(f"chart={chart_path}")
    return score
