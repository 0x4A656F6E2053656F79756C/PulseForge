from __future__ import annotations

import math
import random
import warnings
from pathlib import Path
from typing import Any

import joblib
import numpy as np

from chartgen.core import (
    AUDIO_FEATURE_LEVELS,
    BOS,
    GRID_DIVISION,
    REST_TOKEN,
    clean_generated_tokens,
    default_audio_features,
    difficulty_bucket,
    extract_audio_features,
    get_chart_lane_count,
    get_step_seconds,
    guess_project_root_from_chart,
    mask_lanes,
    parse_meter,
    read_json,
    read_jsonl,
    resolve_audio_path,
    tokens_to_notes,
    write_json,
)
from chartgen.learned import (
    active_mask,
    adjust_generation_probabilities,
    chart_feature,
    make_dataset_row_from_chart,
    profile_similarity,
    profile_rows,
    row_audio_value,
    safe_parse_token,
    sample_from_probabilities,
    update_open_mask,
)

PAD = "<PAD>"
GRU_MODEL_TYPE = "neural_gru_token_model"
TRANSFORMER_MODEL_TYPE = "neural_transformer_token_model"


def require_torch():
    try:
        import torch
        import torch.nn as nn
    except ImportError as exc:
        raise RuntimeError("PyTorch is required. Install with `python3 -m pip install --user torch`.") from exc
    return torch, nn


def token_sort_key(token: str) -> tuple[int, str]:
    if token == REST_TOKEN:
        return (0, token)
    return (1, token)


def build_vocab(rows: list[dict[str, Any]]) -> dict[str, Any]:
    output_tokens = sorted({str(token) for row in rows for token in row["tokens"]}, key=token_sort_key)
    input_tokens = [PAD, BOS] + output_tokens
    buckets = sorted({str(row["difficulty_bucket"]) for row in rows})
    return {
        "output_tokens": output_tokens,
        "input_tokens": input_tokens,
        "token_to_input_id": {token: index for index, token in enumerate(input_tokens)},
        "token_to_output_id": {token: index for index, token in enumerate(output_tokens)},
        "bucket_to_id": {bucket: index for index, bucket in enumerate(buckets)},
        "id_to_bucket": {index: bucket for index, bucket in enumerate(buckets)},
    }


def make_row_arrays(row: dict[str, Any], vocab: dict[str, Any]) -> dict[str, np.ndarray]:
    tokens = [str(token) for token in row["tokens"]]
    length = len(tokens)
    token_to_input_id = vocab["token_to_input_id"]
    token_to_output_id = vocab["token_to_output_id"]
    bucket_to_id = vocab["bucket_to_id"]
    bucket = str(row["difficulty_bucket"])
    meter = float(row.get("meter") or parse_meter(str(row.get("difficulty", ""))) or 10.0)

    prev_ids: list[int] = []
    target_ids: list[int] = []
    open_masks: list[int] = []
    open_mask = 0
    previous = BOS
    for token in tokens:
        prev_ids.append(int(token_to_input_id.get(previous, token_to_input_id[BOS])))
        target_ids.append(int(token_to_output_id[token]))
        open_masks.append(open_mask)
        open_mask = update_open_mask(open_mask, token)
        previous = token

    energy = [row_audio_value(row, "audio_energy", index) for index in range(length)]
    onset = [row_audio_value(row, "audio_onset", index) for index in range(length)]
    return {
        "prev": np.asarray(prev_ids, dtype=np.int64),
        "target": np.asarray(target_ids, dtype=np.int64),
        "energy": np.asarray(energy, dtype=np.int64),
        "onset": np.asarray(onset, dtype=np.int64),
        "phase": np.asarray([index % 16 for index in range(length)], dtype=np.int64),
        "beat_phase": np.asarray([index % GRID_DIVISION for index in range(length)], dtype=np.int64),
        "open_mask": np.asarray(open_masks, dtype=np.int64),
        "bucket": np.full(length, int(bucket_to_id[bucket]), dtype=np.int64),
        "meter": np.full(length, meter / 20.0, dtype=np.float32),
        "position": np.asarray([index / max(1, length) for index in range(length)], dtype=np.float32),
    }


def chunk_arrays(arrays: dict[str, np.ndarray], seq_len: int, pad_input_id: int) -> list[dict[str, np.ndarray]]:
    chunks: list[dict[str, np.ndarray]] = []
    length = int(arrays["target"].shape[0])
    for start in range(0, length, seq_len):
        end = min(length, start + seq_len)
        size = end - start
        chunk: dict[str, np.ndarray] = {}
        for key, values in arrays.items():
            if key == "target":
                padded = np.full(seq_len, -100, dtype=np.int64)
            elif key in ("meter", "position"):
                padded = np.zeros(seq_len, dtype=np.float32)
            elif key == "prev":
                padded = np.full(seq_len, pad_input_id, dtype=np.int64)
            else:
                padded = np.zeros(seq_len, dtype=np.int64)
            padded[:size] = values[start:end]
            chunk[key] = padded
        chunks.append(chunk)
    return chunks


def make_chunks(rows: list[dict[str, Any]], vocab: dict[str, Any], seq_len: int) -> list[dict[str, np.ndarray]]:
    chunks: list[dict[str, np.ndarray]] = []
    pad_id = int(vocab["token_to_input_id"][PAD])
    for row in rows:
        chunks.extend(chunk_arrays(make_row_arrays(row, vocab), seq_len, pad_id))
    return chunks


def batch_chunks(chunks: list[dict[str, np.ndarray]], batch_size: int, rng: random.Random) -> list[list[dict[str, np.ndarray]]]:
    shuffled = chunks[:]
    rng.shuffle(shuffled)
    return [shuffled[index:index + batch_size] for index in range(0, len(shuffled), batch_size)]


def collate(batch: list[dict[str, np.ndarray]], device: Any) -> dict[str, Any]:
    torch, _nn = require_torch()
    keys = batch[0].keys()
    result = {}
    for key in keys:
        stacked = np.stack([item[key] for item in batch])
        if key in ("meter", "position"):
            result[key] = torch.tensor(stacked, dtype=torch.float32, device=device)
        else:
            result[key] = torch.tensor(stacked, dtype=torch.long, device=device)
    return result


class ChartGRU:
    def __new__(cls, *args: Any, **kwargs: Any):
        _torch, nn = require_torch()

        class _ChartGRU(nn.Module):
            def __init__(
                self,
                input_vocab_size: int,
                output_vocab_size: int,
                bucket_count: int,
                hidden_size: int,
                dropout: float,
            ) -> None:
                super().__init__()
                self.token_embedding = nn.Embedding(input_vocab_size, 48)
                self.energy_embedding = nn.Embedding(AUDIO_FEATURE_LEVELS, 8)
                self.onset_embedding = nn.Embedding(AUDIO_FEATURE_LEVELS, 8)
                self.phase_embedding = nn.Embedding(16, 8)
                self.beat_phase_embedding = nn.Embedding(GRID_DIVISION, 4)
                self.open_embedding = nn.Embedding(16, 8)
                self.bucket_embedding = nn.Embedding(bucket_count, 8)
                feature_size = 48 + 8 + 8 + 8 + 4 + 8 + 8 + 2
                self.input_projection = nn.Sequential(
                    nn.Linear(feature_size, hidden_size),
                    nn.GELU(),
                    nn.Dropout(dropout),
                )
                self.rnn = nn.GRU(hidden_size, hidden_size, batch_first=True)
                self.output = nn.Sequential(
                    nn.LayerNorm(hidden_size),
                    nn.Dropout(dropout),
                    nn.Linear(hidden_size, output_vocab_size),
                )

            def forward(self, batch: dict[str, Any], hidden: Any = None) -> tuple[Any, Any]:
                numeric = _torch.stack([batch["meter"], batch["position"]], dim=-1)
                parts = [
                    self.token_embedding(batch["prev"]),
                    self.energy_embedding(batch["energy"].clamp(0, AUDIO_FEATURE_LEVELS - 1)),
                    self.onset_embedding(batch["onset"].clamp(0, AUDIO_FEATURE_LEVELS - 1)),
                    self.phase_embedding(batch["phase"].clamp(0, 15)),
                    self.beat_phase_embedding(batch["beat_phase"].clamp(0, GRID_DIVISION - 1)),
                    self.open_embedding(batch["open_mask"].clamp(0, 15)),
                    self.bucket_embedding(batch["bucket"]),
                    numeric,
                ]
                features = self.input_projection(_torch.cat(parts, dim=-1))
                output, next_hidden = self.rnn(features, hidden)
                return self.output(output), next_hidden

        return _ChartGRU(*args, **kwargs)


class ChartTransformer:
    def __new__(cls, *args: Any, **kwargs: Any):
        _torch, nn = require_torch()

        class _ChartTransformer(nn.Module):
            def __init__(
                self,
                input_vocab_size: int,
                output_vocab_size: int,
                bucket_count: int,
                hidden_size: int,
                num_layers: int,
                num_heads: int,
                max_seq_len: int,
                dropout: float,
            ) -> None:
                super().__init__()
                self.max_seq_len = max(1, int(max_seq_len))
                self.token_embedding = nn.Embedding(input_vocab_size, 64)
                self.energy_embedding = nn.Embedding(AUDIO_FEATURE_LEVELS, 10)
                self.onset_embedding = nn.Embedding(AUDIO_FEATURE_LEVELS, 10)
                self.phase_embedding = nn.Embedding(16, 8)
                self.beat_phase_embedding = nn.Embedding(GRID_DIVISION, 4)
                self.open_embedding = nn.Embedding(16, 8)
                self.bucket_embedding = nn.Embedding(bucket_count, 10)
                self.sequence_embedding = nn.Embedding(self.max_seq_len, hidden_size)
                feature_size = 64 + 10 + 10 + 8 + 4 + 8 + 10 + 2
                self.input_projection = nn.Sequential(
                    nn.Linear(feature_size, hidden_size),
                    nn.GELU(),
                    nn.Dropout(dropout),
                )
                encoder_layer = nn.TransformerEncoderLayer(
                    d_model=hidden_size,
                    nhead=num_heads,
                    dim_feedforward=hidden_size * 4,
                    dropout=dropout,
                    activation="gelu",
                    batch_first=True,
                    norm_first=True,
                )
                with warnings.catch_warnings():
                    warnings.filterwarnings("ignore", message="enable_nested_tensor is True.*")
                    self.encoder = nn.TransformerEncoder(encoder_layer, num_layers=num_layers)
                self.output = nn.Sequential(
                    nn.LayerNorm(hidden_size),
                    nn.Dropout(dropout),
                    nn.Linear(hidden_size, output_vocab_size),
                )

            def forward(self, batch: dict[str, Any], hidden: Any = None) -> tuple[Any, Any]:
                numeric = _torch.stack([batch["meter"], batch["position"]], dim=-1)
                parts = [
                    self.token_embedding(batch["prev"]),
                    self.energy_embedding(batch["energy"].clamp(0, AUDIO_FEATURE_LEVELS - 1)),
                    self.onset_embedding(batch["onset"].clamp(0, AUDIO_FEATURE_LEVELS - 1)),
                    self.phase_embedding(batch["phase"].clamp(0, 15)),
                    self.beat_phase_embedding(batch["beat_phase"].clamp(0, GRID_DIVISION - 1)),
                    self.open_embedding(batch["open_mask"].clamp(0, 15)),
                    self.bucket_embedding(batch["bucket"]),
                    numeric,
                ]
                features = self.input_projection(_torch.cat(parts, dim=-1))
                seq_len = int(features.shape[1])
                sequence_index = _torch.arange(seq_len, device=features.device).clamp(0, self.max_seq_len - 1)
                features = features + self.sequence_embedding(sequence_index).unsqueeze(0)
                causal_mask = _torch.triu(
                    _torch.full((seq_len, seq_len), float("-inf"), device=features.device),
                    diagonal=1,
                )
                encoded = self.encoder(features, mask=causal_mask)
                return self.output(encoded), hidden

        return _ChartTransformer(*args, **kwargs)


def checkpoint_uses_transformer(checkpoint: dict[str, Any]) -> bool:
    architecture = str(checkpoint.get("architecture", "")).lower()
    model_type = str(checkpoint.get("model_type", "")).lower()
    return architecture == "transformer" or "transformer" in model_type


def make_neural_model(
    architecture: str,
    vocab: dict[str, Any],
    hidden_size: int,
    dropout: float,
    seq_len: int,
    num_layers: int,
    num_heads: int,
) -> Any:
    if architecture == "transformer":
        return ChartTransformer(
            input_vocab_size=len(vocab["input_tokens"]),
            output_vocab_size=len(vocab["output_tokens"]),
            bucket_count=len(vocab["bucket_to_id"]),
            hidden_size=hidden_size,
            num_layers=num_layers,
            num_heads=num_heads,
            max_seq_len=seq_len,
            dropout=dropout,
        )
    return ChartGRU(
        input_vocab_size=len(vocab["input_tokens"]),
        output_vocab_size=len(vocab["output_tokens"]),
        bucket_count=len(vocab["bucket_to_id"]),
        hidden_size=hidden_size,
        dropout=dropout,
    )


def split_rows(rows: list[dict[str, Any]], seed: int) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    grouped: dict[str, list[dict[str, Any]]] = {}
    for row in rows:
        grouped.setdefault(str(row["difficulty_bucket"]), []).append(row)
    rng = random.Random(seed)
    train: list[dict[str, Any]] = []
    valid: list[dict[str, Any]] = []
    for bucket_rows in grouped.values():
        shuffled = bucket_rows[:]
        rng.shuffle(shuffled)
        valid_count = max(1, int(round(len(shuffled) * 0.18))) if len(shuffled) > 2 else 1
        valid.extend(shuffled[:valid_count])
        train.extend(shuffled[valid_count:])
    return train, valid


def evaluate_model(model: Any, chunks: list[dict[str, np.ndarray]], batch_size: int, device: Any) -> tuple[float, float, float]:
    torch, nn = require_torch()
    model.eval()
    criterion = nn.CrossEntropyLoss(ignore_index=-100, reduction="sum")
    total_loss = 0.0
    total_count = 0
    total_correct = 0
    total_top3 = 0
    with torch.no_grad():
        for start in range(0, len(chunks), batch_size):
            batch = collate(chunks[start:start + batch_size], device)
            logits, _hidden = model(batch)
            target = batch["target"]
            total_loss += float(criterion(logits.reshape(-1, logits.shape[-1]), target.reshape(-1)).item())
            mask = target.reshape(-1) != -100
            flat_logits = logits.reshape(-1, logits.shape[-1])[mask]
            flat_target = target.reshape(-1)[mask]
            if flat_target.numel() == 0:
                continue
            total_count += int(flat_target.numel())
            prediction = flat_logits.argmax(dim=-1)
            total_correct += int((prediction == flat_target).sum().item())
            top3 = flat_logits.topk(min(3, flat_logits.shape[-1]), dim=-1).indices
            total_top3 += int((top3 == flat_target.unsqueeze(-1)).any(dim=-1).sum().item())
    return (
        total_loss / max(1, total_count),
        total_correct / max(1, total_count),
        total_top3 / max(1, total_count),
    )


def train_neural_model(
    dataset_path: Path,
    out_path: Path,
    report_path: Path,
    seq_len: int,
    epochs: int,
    hidden_size: int,
    batch_size: int,
    seed: int,
    architecture: str = "gru",
    num_layers: int = 2,
    num_heads: int = 4,
) -> None:
    torch, nn = require_torch()
    rows = read_jsonl(dataset_path)
    if not rows:
        raise ValueError("dataset is empty")
    architecture = architecture.lower().strip()
    if architecture not in ("gru", "transformer"):
        raise ValueError("architecture must be 'gru' or 'transformer'")

    torch.manual_seed(seed)
    rng = random.Random(seed)
    device = torch.device("mps" if getattr(torch.backends, "mps", None) and torch.backends.mps.is_available() else "cpu")
    train_rows, valid_rows = split_rows(rows, seed)
    vocab = build_vocab(rows)
    train_chunks = make_chunks(train_rows, vocab, seq_len)
    valid_chunks = make_chunks(valid_rows, vocab, seq_len)

    model = make_neural_model(
        architecture=architecture,
        vocab=vocab,
        hidden_size=hidden_size,
        dropout=0.12,
        seq_len=seq_len,
        num_layers=num_layers,
        num_heads=num_heads,
    ).to(device)
    learning_rate = 0.0012 if architecture == "transformer" else 0.002
    optimizer = torch.optim.AdamW(model.parameters(), lr=learning_rate, weight_decay=0.01)
    criterion = nn.CrossEntropyLoss(ignore_index=-100)

    history: list[dict[str, float]] = []
    for epoch in range(1, epochs + 1):
        model.train()
        losses: list[float] = []
        for batch_items in batch_chunks(train_chunks, batch_size, rng):
            batch = collate(batch_items, device)
            optimizer.zero_grad(set_to_none=True)
            logits, _hidden = model(batch)
            loss = criterion(logits.reshape(-1, logits.shape[-1]), batch["target"].reshape(-1))
            loss.backward()
            torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
            optimizer.step()
            losses.append(float(loss.item()))
        valid_loss, valid_accuracy, valid_top3 = evaluate_model(model, valid_chunks, batch_size, device)
        train_loss = sum(losses) / max(1, len(losses))
        history.append({
            "epoch": float(epoch),
            "train_loss": train_loss,
            "valid_loss": valid_loss,
            "valid_accuracy": valid_accuracy,
            "valid_top3": valid_top3,
        })
        print(
            f"epoch {epoch:02d}/{epochs} train_loss={train_loss:.4f} "
            f"valid_loss={valid_loss:.4f} acc={valid_accuracy:.3f} top3={valid_top3:.3f}"
        )

    checkpoint = {
        "model_type": TRANSFORMER_MODEL_TYPE if architecture == "transformer" else GRU_MODEL_TYPE,
        "model_version": 2 if architecture == "transformer" else 1,
        "architecture": architecture,
        "seq_len": seq_len,
        "hidden_size": hidden_size,
        "num_layers": num_layers,
        "num_heads": num_heads,
        "vocab": vocab,
        "profile": profile_rows(rows),
        "state_dict": model.state_dict(),
        "history": history,
    }
    out_path.parent.mkdir(parents=True, exist_ok=True)
    torch.save(checkpoint, out_path)

    last = history[-1]
    lines = [
        "# Neural Generator Report",
        "",
        f"Model: `{checkpoint['model_type']}`",
        f"Device: `{device}`",
        f"Charts: {len(rows)}",
        f"Train charts: {len(train_rows)}",
        f"Validation charts: {len(valid_rows)}",
        f"Output tokens: {len(vocab['output_tokens'])}",
        f"Architecture: `{architecture}`",
        f"Sequence length: {seq_len}",
        f"Hidden size: {hidden_size}",
        f"Layers: {num_layers}",
        f"Heads: {num_heads}",
        f"Learning rate: {learning_rate}",
        f"Epochs: {epochs}",
        "",
        "| Epoch | Train Loss | Valid Loss | Accuracy | Top-3 |",
        "| ---: | ---: | ---: | ---: | ---: |",
    ]
    for item in history:
        lines.append(
            f"| {int(item['epoch'])} | {item['train_loss']:.4f} | {item['valid_loss']:.4f} | "
            f"{item['valid_accuracy']:.3f} | {item['valid_top3']:.3f} |"
        )
    lines.extend([
        "",
        f"Final validation loss: {last['valid_loss']:.4f}",
        f"Final validation accuracy: {last['valid_accuracy']:.3f}",
        f"Final validation top-3: {last['valid_top3']:.3f}",
    ])
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text("\n".join(lines) + "\n", encoding="utf-8")

    print(f"model: {out_path}")
    print(f"report: {report_path}")


def load_neural_model(model_path: Path, device: Any) -> tuple[dict[str, Any], Any]:
    torch, _nn = require_torch()
    checkpoint = torch.load(model_path, map_location=device)
    vocab = checkpoint["vocab"]
    architecture = "transformer" if checkpoint_uses_transformer(checkpoint) else "gru"
    model = make_neural_model(
        architecture=architecture,
        vocab=vocab,
        hidden_size=int(checkpoint["hidden_size"]),
        dropout=0.0,
        seq_len=int(checkpoint.get("seq_len", 192)),
        num_layers=int(checkpoint.get("num_layers", 2)),
        num_heads=int(checkpoint.get("num_heads", 4)),
    ).to(device)
    model.load_state_dict(checkpoint["state_dict"])
    model.eval()
    return checkpoint, model


def make_generation_window_batch(history: dict[str, list[Any]], start: int, device: Any) -> dict[str, Any]:
    torch, _nn = require_torch()
    return {
        "prev": torch.tensor([history["prev"][start:]], dtype=torch.long, device=device),
        "energy": torch.tensor([history["energy"][start:]], dtype=torch.long, device=device),
        "onset": torch.tensor([history["onset"][start:]], dtype=torch.long, device=device),
        "phase": torch.tensor([history["phase"][start:]], dtype=torch.long, device=device),
        "beat_phase": torch.tensor([history["beat_phase"][start:]], dtype=torch.long, device=device),
        "open_mask": torch.tensor([history["open_mask"][start:]], dtype=torch.long, device=device),
        "bucket": torch.tensor([history["bucket"][start:]], dtype=torch.long, device=device),
        "meter": torch.tensor([history["meter"][start:]], dtype=torch.float32, device=device),
        "position": torch.tensor([history["position"][start:]], dtype=torch.float32, device=device),
    }


def make_single_step_batch(
    prev_id: int,
    energy: int,
    onset: int,
    index: int,
    open_mask: int,
    bucket_id: int,
    meter: float,
    length: int,
    device: Any,
) -> dict[str, Any]:
    torch, _nn = require_torch()
    return {
        "prev": torch.tensor([[prev_id]], dtype=torch.long, device=device),
        "energy": torch.tensor([[energy]], dtype=torch.long, device=device),
        "onset": torch.tensor([[onset]], dtype=torch.long, device=device),
        "phase": torch.tensor([[index % 16]], dtype=torch.long, device=device),
        "beat_phase": torch.tensor([[index % GRID_DIVISION]], dtype=torch.long, device=device),
        "open_mask": torch.tensor([[open_mask]], dtype=torch.long, device=device),
        "bucket": torch.tensor([[bucket_id]], dtype=torch.long, device=device),
        "meter": torch.tensor([[meter]], dtype=torch.float32, device=device),
        "position": torch.tensor([[index / max(1, length)]], dtype=torch.float32, device=device),
    }


def append_generation_history(
    history: dict[str, list[Any]],
    prev_id: int,
    energy: int,
    onset: int,
    index: int,
    open_mask: int,
    bucket_id: int,
    meter: float,
    length: int,
) -> None:
    history["prev"].append(prev_id)
    history["energy"].append(energy)
    history["onset"].append(onset)
    history["phase"].append(index % 16)
    history["beat_phase"].append(index % GRID_DIVISION)
    history["open_mask"].append(open_mask)
    history["bucket"].append(bucket_id)
    history["meter"].append(meter)
    history["position"].append(index / max(1, length))


def target_active_rate_for_meter(meter_level: float) -> float:
    if meter_level <= 0.0:
        return 0.50
    return max(0.30, min(0.62, 0.28 + meter_level * 0.018))


def target_hold_rate_for_meter(meter_level: float) -> float:
    if meter_level <= 0.0:
        return 0.05
    return max(0.030, min(0.095, 0.024 + meter_level * 0.0045))


def apply_playability_density_control(
    classes: np.ndarray,
    probabilities: np.ndarray,
    meter_level: float,
    active_so_far: int,
    index: int,
    hold_so_far: int,
    recent_hold_steps: list[int],
    energy: int,
    onset: int,
) -> np.ndarray:
    adjusted = np.asarray(probabilities, dtype=np.float64).copy()
    target_active = target_active_rate_for_meter(meter_level)
    target_hold = target_hold_rate_for_meter(meter_level)
    current_active = active_so_far / max(1, index)
    current_hold = hold_so_far / max(1, index)
    too_dense = current_active > target_active * 1.02
    very_dense = current_active > target_active * 1.12
    too_sparse = current_active < target_active * 0.88
    recent_8 = sum(1 for step in recent_hold_steps if index - step <= 8)
    recent_16 = sum(1 for step in recent_hold_steps if index - step <= 16)
    recent_32 = sum(1 for step in recent_hold_steps if index - step <= 32)

    for class_index, token in enumerate(classes):
        token_text = str(token)
        tap_mask, hold_start_mask, _hold_end_mask = safe_parse_token(token_text)
        activity = tap_mask | hold_start_mask
        is_active = bool(activity)
        chord_size = len(mask_lanes(activity, 4))
        hold_chord_size = len(mask_lanes(hold_start_mask, 4))

        if is_active and very_dense:
            adjusted[class_index] *= 0.18
        elif is_active and too_dense:
            adjusted[class_index] *= 0.38
        elif is_active and too_sparse:
            adjusted[class_index] *= 1.16

        if token_text == REST_TOKEN and too_dense:
            adjusted[class_index] *= 2.1 if very_dense else 1.55
        elif token_text == REST_TOKEN and too_sparse:
            adjusted[class_index] *= 0.78

        if chord_size >= 4:
            adjusted[class_index] *= 0.10
        elif chord_size == 3:
            adjusted[class_index] *= 0.22 if meter_level < 18.0 else 0.35
        elif chord_size == 2:
            if meter_level < 14.0:
                adjusted[class_index] *= 0.66
            elif meter_level < 18.0:
                adjusted[class_index] *= 0.82

        if hold_start_mask:
            adjusted[class_index] *= 0.94
            if current_hold > target_hold * 1.35:
                adjusted[class_index] *= 0.28
            elif current_hold > target_hold * 1.05:
                adjusted[class_index] *= 0.52
            elif current_hold < target_hold * 0.65 and energy >= 2 and onset >= 1:
                adjusted[class_index] *= 1.16

            if recent_8 >= 1:
                adjusted[class_index] *= 0.62
            if recent_16 >= 2:
                adjusted[class_index] *= 0.42
            if recent_32 >= 4:
                adjusted[class_index] *= 0.30
            if hold_chord_size >= 2:
                adjusted[class_index] *= 0.34
            if energy == 0:
                adjusted[class_index] *= 0.58
            elif onset == 0 and energy <= 1:
                adjusted[class_index] *= 0.76

    if adjusted.sum() <= 0.0:
        return np.asarray(probabilities, dtype=np.float64)
    return adjusted / adjusted.sum()


def decluster_hold_notes(notes: list[dict[str, Any]], meter_level: float) -> list[dict[str, Any]]:
    window_seconds = 1.20
    max_holds_in_window = 3 if meter_level >= 18.0 else 2
    recent_hold_times: list[float] = []
    output: list[dict[str, Any]] = []

    for note in sorted(notes, key=lambda item: (float(item.get("time", 0.0)), int(item.get("lane", 0)))):
        converted = dict(note)
        if "end_time" in converted:
            note_time = float(converted.get("time", 0.0))
            recent_hold_times = [time for time in recent_hold_times if note_time - time <= window_seconds]
            if len(recent_hold_times) >= max_holds_in_window:
                converted.pop("end_time", None)
                converted["type"] = "tap"
            else:
                recent_hold_times.append(note_time)
        output.append(converted)

    return output


def generate_neural_chart(
    model_path: Path,
    source_chart_path: Path,
    difficulty: str,
    out_path: Path,
    seed: int,
    temperature: float,
    duration_override: float | None,
    top_k: int,
) -> None:
    torch, _nn = require_torch()
    rng = random.Random(seed)
    device = torch.device("mps" if getattr(torch.backends, "mps", None) and torch.backends.mps.is_available() else "cpu")
    checkpoint, model = load_neural_model(model_path, device)
    is_transformer = checkpoint_uses_transformer(checkpoint)
    model_type = TRANSFORMER_MODEL_TYPE if is_transformer else GRU_MODEL_TYPE
    max_context = int(checkpoint.get("seq_len", 192))
    if is_transformer:
        max_context = min(max_context, int(checkpoint.get("generation_context", 64)))
    vocab = checkpoint["vocab"]
    output_tokens = vocab["output_tokens"]
    output_classes = np.asarray(output_tokens)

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
    resolved_audio = resolve_audio_path(str(source_meta.get("audio", "")), project_root)
    audio_features = default_audio_features(length, False)
    if resolved_audio is not None:
        audio_features = extract_audio_features(resolved_audio, step_seconds, length)

    bucket = difficulty_bucket(difficulty)
    bucket_id = int(vocab["bucket_to_id"].get(bucket, vocab["bucket_to_id"].get("hard", 0)))
    meter_level = float(parse_meter(difficulty) or parse_meter(str(source_meta.get("difficulty", ""))) or 10)
    meter = meter_level / 20.0
    previous_token = BOS
    open_mask = 0
    active_so_far = 0
    hold_so_far = 0
    recent_hold_steps: list[int] = []
    hidden = None
    generated: list[str] = []
    history: dict[str, list[Any]] = {
        "prev": [],
        "energy": [],
        "onset": [],
        "phase": [],
        "beat_phase": [],
        "open_mask": [],
        "bucket": [],
        "meter": [],
        "position": [],
    }

    with torch.no_grad():
        for index in range(length):
            prev_id = int(vocab["token_to_input_id"].get(previous_token, vocab["token_to_input_id"][BOS]))
            energy = int(audio_features["audio_energy"][index])
            onset = int(audio_features["audio_onset"][index])
            if is_transformer:
                append_generation_history(
                    history=history,
                    prev_id=prev_id,
                    energy=energy,
                    onset=onset,
                    index=index,
                    open_mask=open_mask,
                    bucket_id=bucket_id,
                    meter=meter,
                    length=length,
                )
                start = max(0, len(history["prev"]) - max_context)
                batch = make_generation_window_batch(history, start, device)
                logits, hidden = model(batch, hidden)
                probabilities = torch.softmax(logits[0, -1], dim=-1).detach().cpu().numpy()
            else:
                batch = make_single_step_batch(
                    prev_id=prev_id,
                    energy=energy,
                    onset=onset,
                    index=index,
                    open_mask=open_mask,
                    bucket_id=bucket_id,
                    meter=meter,
                    length=length,
                    device=device,
                )
                logits, hidden = model(batch, hidden)
                probabilities = torch.softmax(logits[0, 0], dim=-1).detach().cpu().numpy()
            probabilities = adjust_generation_probabilities(
                output_classes,
                probabilities,
                bucket,
                checkpoint["profile"],
                active_so_far,
                index,
                energy,
                onset,
                open_mask,
                hold_so_far,
            )
            probabilities = apply_playability_density_control(
                output_classes,
                probabilities,
                meter_level,
                active_so_far,
                index,
                hold_so_far,
                recent_hold_steps,
                energy,
                onset,
            )
            token = sample_from_probabilities(output_classes, probabilities, rng, temperature, top_k)
            generated.append(token)
            if active_mask(token):
                active_so_far += 1
            _tap_mask, hold_start_mask, _hold_end_mask = safe_parse_token(token)
            hold_start_count = len(mask_lanes(hold_start_mask, lane_count))
            if hold_start_count:
                hold_so_far += 1
                recent_hold_steps.extend([index] * hold_start_count)
                recent_hold_steps = [step for step in recent_hold_steps if index - step <= 32]
            open_mask = update_open_mask(open_mask, token)
            previous_token = token

    tokens = clean_generated_tokens(generated, lane_count)
    notes = tokens_to_notes(tokens, step_seconds, duration, lane_count)
    notes = decluster_hold_notes(notes, meter_level)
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
            "source": f"ml_chartgen {model_type}",
            "generator_model": str(model_path),
            "generator_model_type": model_type,
            "generator_seed": seed,
            "generator_temperature": temperature,
            "generator_top_k": top_k,
            "generator_audio_features": bool(audio_features["audio_features_available"]),
            "generator_audio_feature_source": str(audio_features["audio_feature_source"]),
            "generator_hold_target_rate": round(target_hold_rate_for_meter(meter_level), 4),
            "generator_hold_style_filter": "decluster_v1",
            "hold_count": hold_count,
        },
        "notes": notes,
    }
    write_json(out_path, chart)
    print(f"generated {len(notes)} objects, {hold_count} holds")
    print(f"chart: {out_path}")


def reward_score_chart_file(reward_model_path: Path, chart_path: Path) -> tuple[float, float, float]:
    reward_model = joblib.load(reward_model_path)
    row = make_dataset_row_from_chart(chart_path)
    feature = chart_feature(row)
    matrix = reward_model["vectorizer"].transform([feature])
    classifier_score = float(reward_model["classifier"].predict_proba(matrix)[0, 1])
    profile_score = profile_similarity(feature, reward_model.get("profile_stats", {}))
    blend_weight = float(reward_model.get("blend_weight", 1.0))
    score = classifier_score * blend_weight + profile_score * (1.0 - blend_weight)
    return score, classifier_score, profile_score


def rerank_neural_chart(
    model_path: Path,
    reward_model_path: Path,
    source_chart_path: Path,
    difficulty: str,
    out_path: Path,
    candidates: int,
    seed: int,
    temperature: float,
    duration_override: float | None,
    top_k: int,
) -> None:
    if candidates < 1:
        raise ValueError("candidates must be at least 1")

    temp_dir = out_path.parent / ".rerank_tmp" / out_path.stem
    temp_dir.mkdir(parents=True, exist_ok=True)
    best: dict[str, Any] | None = None

    try:
        for index in range(candidates):
            candidate_seed = seed + index * 101
            candidate_path = temp_dir / f"candidate_{index + 1:02d}.json"
            generate_neural_chart(
                model_path=model_path,
                source_chart_path=source_chart_path,
                difficulty=difficulty,
                out_path=candidate_path,
                seed=candidate_seed,
                temperature=temperature,
                duration_override=duration_override,
                top_k=top_k,
            )
            score, classifier_score, profile_score = reward_score_chart_file(reward_model_path, candidate_path)
            print(
                f"candidate {index + 1:02d}/{candidates} "
                f"seed={candidate_seed} reward={score:.3f} "
                f"classifier={classifier_score:.3f} profile={profile_score:.3f}"
            )
            if best is None or score > float(best["score"]):
                best = {
                    "path": candidate_path,
                    "score": score,
                    "classifier_score": classifier_score,
                    "profile_score": profile_score,
                    "seed": candidate_seed,
                }

        if best is None:
            raise RuntimeError("no candidates generated")

        chart = read_json(Path(best["path"]))
        chart.setdefault("meta", {})
        generator_model_type = str(chart["meta"].get("generator_model_type", "neural_model"))
        chart["meta"].update({
            "source": f"ml_chartgen {generator_model_type} reward_reranked",
            "reward_model": str(reward_model_path),
            "reward_score": round(float(best["score"]), 4),
            "reward_classifier_score": round(float(best["classifier_score"]), 4),
            "reward_profile_similarity": round(float(best["profile_score"]), 4),
            "rerank_candidates": candidates,
            "generator_seed": int(best["seed"]),
        })
        write_json(out_path, chart)
        print(
            f"selected seed={best['seed']} reward={float(best['score']):.3f} "
            f"classifier={float(best['classifier_score']):.3f} "
            f"profile={float(best['profile_score']):.3f}"
        )
        print(f"chart: {out_path}")
    finally:
        for path in temp_dir.glob("*.json"):
            path.unlink(missing_ok=True)
        try:
            temp_dir.rmdir()
            temp_dir.parent.rmdir()
        except OSError:
            pass
