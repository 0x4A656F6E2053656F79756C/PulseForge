#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import math
import re
import ssl
import tarfile
import urllib.request
from pathlib import Path
from typing import Any


DATASET = "project-riz/osu-beatmaps"
BASE_URL = f"https://huggingface.co/datasets/{DATASET}/resolve/main"


def slugify(value: str) -> str:
    text = re.sub(r"[^A-Za-z0-9가-힣]+", "_", value).strip("_").lower()
    return text or "untitled"


def parse_sections(content: str) -> dict[str, list[str]]:
    sections: dict[str, list[str]] = {}
    current = ""
    for raw_line in content.splitlines():
        line = raw_line.strip()
        if not line or line.startswith("//"):
            continue
        if line.startswith("[") and line.endswith("]"):
            current = line[1:-1]
            sections.setdefault(current, [])
        elif current:
            sections.setdefault(current, []).append(line)
    return sections


def parse_key_value_lines(lines: list[str]) -> dict[str, str]:
    values: dict[str, str] = {}
    for line in lines:
        if ":" not in line:
            continue
        key, value = line.split(":", 1)
        values[key.strip()] = value.strip()
    return values


def first_bpm(timing_lines: list[str]) -> float:
    for line in timing_lines:
        parts = line.split(",")
        if len(parts) < 2:
            continue
        try:
            beat_length = float(parts[1])
        except ValueError:
            continue
        if beat_length > 0:
            return 60000.0 / beat_length
    return 120.0


def parse_hit_objects(lines: list[str], keys: int) -> tuple[list[dict[str, Any]], float]:
    notes: list[dict[str, Any]] = []
    last_time = 0.0
    for line in lines:
        parts = line.split(",")
        if len(parts) < 5:
            continue
        try:
            x = int(parts[0])
            time_ms = int(parts[2])
            object_type = int(parts[3])
        except ValueError:
            continue
        lane = max(0, min(keys - 1, math.floor(x * keys / 512.0)))
        start = round(time_ms / 1000.0, 3)
        note: dict[str, Any] = {
            "time": start,
            "lane": lane,
            "type": "tap",
        }
        if object_type & 128 and len(parts) >= 6:
            end_raw = parts[5].split(":", 1)[0]
            try:
                end = max(start, int(end_raw) / 1000.0)
            except ValueError:
                end = start
            if end > start + 0.055:
                note["end_time"] = round(end, 3)
                note["type"] = "hold"
                last_time = max(last_time, end)
            else:
                last_time = max(last_time, start)
        else:
            last_time = max(last_time, start)
        notes.append(note)
    notes.sort(key=lambda item: (float(item["time"]), int(item["lane"])))
    return notes, last_time


def osu_mode(content: str) -> int | None:
    match = re.search(r"^Mode\s*:\s*(\d+)\s*$", content, flags=re.MULTILINE)
    return int(match.group(1)) if match else None


def convert_osu_mania_chart(
    beatmap: dict[str, Any],
    content: str,
    audio_name: str,
    keys_filter: int | None,
) -> dict[str, Any] | None:
    if osu_mode(content) != 3:
        return None

    sections = parse_sections(content)
    general = parse_key_value_lines(sections.get("General", []))
    metadata = parse_key_value_lines(sections.get("Metadata", []))
    difficulty = parse_key_value_lines(sections.get("Difficulty", []))

    try:
        keys = int(round(float(difficulty.get("CircleSize", "4"))))
    except ValueError:
        keys = 4
    if keys_filter is not None and keys != keys_filter:
        return None
    if keys < 4 or keys > 6:
        return None

    notes, last_time = parse_hit_objects(sections.get("HitObjects", []), keys)
    if not notes:
        return None

    stars = beatmap.get("difficultyrating", beatmap.get("diff_rating", 0.0))
    try:
        star_value = float(stars)
    except (TypeError, ValueError):
        star_value = 0.0
    level = max(1, min(30, int(round(star_value * 2.5)))) if star_value > 0 else max(1, min(30, int(round(len(notes) / max(30.0, last_time) * 2.0))))

    version = str(metadata.get("Version", beatmap.get("version", "Edit")))
    title = str(metadata.get("TitleUnicode", metadata.get("Title", beatmap.get("title", "Untitled"))))
    artist = str(metadata.get("ArtistUnicode", metadata.get("Artist", beatmap.get("artist", "Unknown"))))
    source_id = beatmap.get("beatmap_id", beatmap.get("id", "unknown"))
    bpm = first_bpm(sections.get("TimingPoints", []))

    return {
        "meta": {
            "title": title,
            "artist": artist,
            "bpm": round(bpm, 3),
            "duration": round(max(float(general.get("PreviewTime", 0)) / 1000.0, last_time + 1.0), 3),
            "difficulty": f"osu!mania {version} {level}",
            "lane_count": keys,
            "key_mode": f"{keys}K",
            "audio": f"audio/{audio_name}",
            "source": "project-riz/osu-beatmaps osu!mania",
            "source_dataset": DATASET,
            "source_beatmap_id": source_id,
            "source_version": version,
            "osu_star_rating": star_value,
            "note_count": len(notes),
            "hold_count": sum(1 for note in notes if "end_time" in note),
        },
        "notes": notes,
    }


def shard_url(variant: str, index: int) -> str:
    return f"{BASE_URL}/{variant}/data-{index:06d}.tar"


def save_chart(chart: dict[str, Any], out_dir: Path, sample_id: str, chart_index: int) -> Path:
    meta = chart["meta"]
    key_mode = str(meta["key_mode"]).lower()
    name = f"{sample_id}_{chart_index:02d}_{slugify(str(meta['title']))}_{slugify(str(meta['source_version']))}.json"
    path = out_dir / "charts" / key_mode / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(chart, indent=2, ensure_ascii=False), encoding="utf-8")
    return path


def chart_level(chart: dict[str, Any]) -> int:
    difficulty = str(chart.get("meta", {}).get("difficulty", ""))
    matches = re.findall(r"\d+", difficulty)
    return int(matches[-1]) if matches else 0


def stream_shard(
    variant: str,
    shard_index: int,
    out_dir: Path,
    keys_filter: int | None,
    min_level: int,
    max_charts: int,
    insecure: bool,
) -> list[Path]:
    saved: list[Path] = []
    pending_audio: dict[str, list[dict[str, Any]]] = {}
    url = shard_url(variant, shard_index)
    print(f"streaming {url}")
    request = urllib.request.Request(url, headers={"User-Agent": "PulseForge osu!mania sampler"})
    context = ssl._create_unverified_context() if insecure else None
    with urllib.request.urlopen(request, timeout=60, context=context) as response:
        with tarfile.open(fileobj=response, mode="r|*") as tar:
            for member in tar:
                if max_charts > 0 and len(saved) >= max_charts:
                    break
                extracted = tar.extractfile(member)
                if extracted is None:
                    continue
                stem = Path(member.name).stem
                if member.name.endswith(".json"):
                    payload = json.loads(extracted.read().decode("utf-8"))
                    audio_ext = ".opus" if variant == "compressed" else ".mp3"
                    audio_name = f"{stem}{audio_ext}"
                    charts: list[dict[str, Any]] = []
                    for beatmap in payload.get("beatmaps", []):
                        content = str(beatmap.get("content", ""))
                        chart = convert_osu_mania_chart(beatmap, content, audio_name, keys_filter)
                        if chart is not None:
                            if min_level > 0 and chart_level(chart) < min_level:
                                continue
                            charts.append(chart)
                    if charts:
                        pending_audio[stem] = charts
                elif stem in pending_audio:
                    audio_path = out_dir / "audio" / Path(member.name).name
                    audio_path.parent.mkdir(parents=True, exist_ok=True)
                    audio_path.write_bytes(extracted.read())
                    for chart_index, chart in enumerate(pending_audio.pop(stem)):
                        if max_charts > 0 and len(saved) >= max_charts:
                            break
                        chart["meta"]["audio"] = str(audio_path.resolve())
                        saved_path = save_chart(chart, out_dir, stem, chart_index)
                        saved.append(saved_path)
                        print(f"saved {saved_path}")
    return saved


def main() -> None:
    parser = argparse.ArgumentParser(description="Download osu!mania charts from project-riz/osu-beatmaps WebDataset shards.")
    parser.add_argument("--variant", choices=["compressed", "original"], default="compressed")
    parser.add_argument("--out-dir", type=Path, default=Path("data/raw/osu_mania"))
    parser.add_argument("--start-shard", type=int, default=0)
    parser.add_argument("--shards", type=int, default=1)
    parser.add_argument("--keys", type=int, default=4, help="Filter by key count. Use 0 to keep 4K-6K.")
    parser.add_argument("--min-level", type=int, default=0)
    parser.add_argument("--max-charts", type=int, default=20)
    parser.add_argument("--insecure", action="store_true", help="Disable TLS verification if local Python certificates are broken.")
    args = parser.parse_args()

    keys_filter = None if args.keys == 0 else args.keys
    args.out_dir.mkdir(parents=True, exist_ok=True)
    all_saved: list[Path] = []
    for shard_index in range(args.start_shard, args.start_shard + args.shards):
        remaining = args.max_charts - len(all_saved) if args.max_charts > 0 else 0
        if args.max_charts > 0 and remaining <= 0:
            break
        saved = stream_shard(args.variant, shard_index, args.out_dir, keys_filter, args.min_level, remaining, args.insecure)
        all_saved.extend(saved)
    print(f"downloaded {len(all_saved)} osu!mania charts into {args.out_dir}")


if __name__ == "__main__":
    main()
