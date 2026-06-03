#!/usr/bin/env python3
from __future__ import annotations

import json
import re
import shutil
from dataclasses import dataclass
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[1]
SOURCE_ROOTS = [
    ROOT / "third_party" / "outfox_serenity_all_in_one" / "OutFox Serenity Volume 2",
    ROOT / "third_party" / "outfox_serenity_all_in_one" / "OutFox Serenity Volume 1",
    ROOT / "third_party" / "outfox_serenity" / "OutFox Serenity Volume 2.5",
]
AUDIO_OUT = ROOT / "assets" / "audio" / "outfox_serenity"
CHART_OUT = ROOT / "data" / "charts" / "outfox_serenity"
LICENSE_OUT = ROOT / "docs" / "licenses" / "outfox_serenity"
SUPPORTED_STEP_TYPES = {
    "dance-single": ("", 4),
    "pump-single": ("5K Pump ", 5),
    "gdgf-five": ("5K Guitar ", 5),
    "ez2-single": ("5K EZ2 ", 5),
    "kb6-single": ("6K ", 6),
}


@dataclass(frozen=True)
class ImportCandidate:
    slug: str
    folder: Path
    ssc_path: Path
    audio_path: Path
    credit_path: Path
    source_name: str
    title_hint: str


def parse_tags(text: str) -> list[tuple[str, str]]:
    text = re.sub(r"//.*", "", text)
    return [(key.upper(), value.strip()) for key, value in re.findall(r"#([A-Za-z0-9]+):(.*?);", text, re.S)]


def parse_ssc(path: Path) -> tuple[dict[str, str], list[dict[str, str]]]:
    tags = parse_tags(path.read_text(encoding="utf-8", errors="ignore"))
    global_tags: dict[str, str] = {}
    charts: list[dict[str, str]] = []
    current: dict[str, str] | None = None

    for key, value in tags:
        if key == "NOTEDATA":
            if current is not None:
                charts.append(current)
            current = {}
            continue
        if current is None:
            global_tags[key] = value
        else:
            current[key] = value

    if current is not None:
        charts.append(current)

    return global_tags, charts


def parse_timing_pairs(raw: str) -> list[tuple[float, float]]:
    pairs: list[tuple[float, float]] = []
    for chunk in re.split(r",|\n", raw):
        chunk = chunk.strip()
        if not chunk or "=" not in chunk:
            continue
        left, right = chunk.split("=", 1)
        try:
            pairs.append((float(left.strip()), float(right.strip())))
        except ValueError:
            continue
    return sorted(pairs)


def bpm_at_beat(beat: float, bpms: list[tuple[float, float]]) -> float:
    if not bpms:
        return 120.0

    current_bpm = bpms[0][1]
    for bpm_beat, bpm in bpms:
        if bpm_beat > beat:
            break
        current_bpm = bpm
    return current_bpm


def bpm_span_seconds(start_beat: float, end_beat: float, bpms: list[tuple[float, float]]) -> float:
    if end_beat <= start_beat:
        return 0.0
    if not bpms:
        bpms = [(0.0, 120.0)]

    elapsed = 0.0
    current_beat = start_beat
    current_bpm = bpm_at_beat(start_beat, bpms)

    for next_beat, next_bpm in bpms:
        if next_beat <= start_beat:
            continue
        if next_beat >= end_beat:
            break
        elapsed += (next_beat - current_beat) * 60.0 / current_bpm
        current_beat = next_beat
        current_bpm = next_bpm

    elapsed += (end_beat - current_beat) * 60.0 / current_bpm
    return elapsed


def is_beat_warped(beat: float, warps: list[tuple[float, float]]) -> bool:
    return any(warp_beat <= beat < warp_beat + warp_length for warp_beat, warp_length in warps)


def beat_to_seconds(beat: float, bpms: list[tuple[float, float]], stops: list[tuple[float, float]], offset: float, warps: list[tuple[float, float]] | None = None) -> float:
    if not bpms:
        bpms = [(0.0, 120.0)]
    if warps is None:
        warps = []

    first_beat = bpms[0][0]
    elapsed = offset + bpm_span_seconds(first_beat, beat, bpms)

    for warp_beat, warp_length in warps:
        overlap_start = max(first_beat, warp_beat)
        overlap_end = min(beat, warp_beat + warp_length)
        if overlap_end > overlap_start:
            elapsed -= bpm_span_seconds(overlap_start, overlap_end, bpms)

    elapsed += sum(
        duration
        for stop_beat, duration in stops
        if stop_beat <= beat and not is_beat_warped(stop_beat, warps)
    )
    return max(0.0, elapsed)


def make_tap(time: float, lane: int) -> dict[str, float | int | str]:
    return {"time": round(time, 3), "lane": lane, "type": "tap"}


def make_hold(start_time: float, end_time: float, lane: int) -> dict[str, float | int | str]:
    return {
        "time": round(start_time, 3),
        "end_time": round(end_time, 3),
        "lane": lane,
        "type": "hold",
    }


def parse_notes(notes_raw: str, bpms: list[tuple[float, float]], stops: list[tuple[float, float]], offset: float, lane_count: int, warps: list[tuple[float, float]] | None = None) -> list[dict[str, float | int | str]]:
    if warps is None:
        warps = []

    notes: list[dict[str, float | int | str]] = []
    open_holds: list[float | None] = [None] * lane_count
    measures = [measure.strip() for measure in notes_raw.strip().split(",")]

    for measure_index, measure in enumerate(measures):
        rows = [row.strip() for row in measure.splitlines() if row.strip()]
        rows = [row for row in rows if set(row) <= set("01234MFX")]
        if not rows:
            continue

        for row_index, row in enumerate(rows):
            beat = measure_index * 4.0 + row_index * 4.0 / len(rows)
            time = beat_to_seconds(beat, bpms, stops, offset, warps)
            beat_warped = is_beat_warped(beat, warps)
            for lane, char in enumerate(row[:lane_count]):
                if beat_warped:
                    if char == "3":
                        start_time = open_holds[lane]
                        open_holds[lane] = None
                        if start_time is not None:
                            if time > start_time + 0.055:
                                notes.append(make_hold(start_time, time, lane))
                            else:
                                notes.append(make_tap(start_time, lane))
                    continue
                if char == "1":
                    if open_holds[lane] is not None:
                        notes.append(make_tap(float(open_holds[lane]), lane))
                        open_holds[lane] = None
                    notes.append(make_tap(time, lane))
                elif char in ("2", "4"):
                    if open_holds[lane] is not None:
                        notes.append(make_tap(float(open_holds[lane]), lane))
                    open_holds[lane] = time
                elif char == "3":
                    start_time = open_holds[lane]
                    open_holds[lane] = None
                    if start_time is None:
                        continue
                    if time > start_time + 0.055:
                        notes.append(make_hold(start_time, time, lane))
                    else:
                        notes.append(make_tap(start_time, lane))

    for lane, start_time in enumerate(open_holds):
        if start_time is not None:
            notes.append(make_tap(start_time, lane))

    notes.sort(key=lambda note: (float(note["time"]), int(note["lane"])))
    return notes


def safe_name(value: str) -> str:
    value = value.lower()
    value = re.sub(r"[^a-z0-9]+", "_", value)
    return value.strip("_") or "song"


def strip_variant_suffix(value: str) -> str:
    return re.sub(r"\s+\((GH|BMS)\)$", "", value, flags=re.I)


def is_variant_folder(path: Path) -> bool:
    return bool(re.search(r"\s+\((GH|BMS)\)$", path.name, flags=re.I))


def find_credit_file(folder: Path, variant_folder: Path | None = None) -> Path | None:
    candidates = [
        folder / "license.txt",
        folder / "credits.txt",
        folder / "Credits.ini",
    ]
    if variant_folder is not None:
        candidates.extend([
            variant_folder / "license.txt",
            variant_folder / "credits.txt",
            variant_folder / "Credits.ini",
        ])
    for path in candidates:
        if path.exists():
            return path
    return None


def extract_named_section(text: str, name: str) -> str:
    lines = text.splitlines()
    start = None
    header = re.compile(rf"^\s*(#|\[)\s*{re.escape(name)}\b", re.I)
    next_header = re.compile(r"^\s*(#\s*[A-Za-z]|\[[^\]]+\])")

    for index, line in enumerate(lines):
        if header.search(line):
            start = index
            break
    if start is None:
        return text

    end = len(lines)
    for index in range(start + 1, len(lines)):
        if next_header.search(lines[index]):
            end = index
            break
    return "\n".join(lines[start:end]).strip()


def music_license_is_usable(credit_path: Path) -> bool:
    text = credit_path.read_text(encoding="utf-8", errors="ignore")
    music = extract_named_section(text, "Music")
    if re.search(r"(?i)(noncommercial|by\s*-?\s*nc|by-nc)", music):
        return False
    return bool(re.search(r"(?i)(cc\s*-?\s*by|creative commons|attribution-sharealike|attribution\s+4\.0|attribution\s+3\.0)", music))


def find_ssc(folder: Path) -> Path | None:
    files = sorted(folder.glob("*.ssc"))
    if not files:
        return None
    return files[0]


def find_audio(folder: Path, variant_folder: Path | None, global_tags: dict[str, str]) -> Path | None:
    if variant_folder is not None:
        full_mix = variant_folder / "song.ogg"
        if full_mix.exists():
            return full_mix

    music = global_tags.get("MUSIC", "")
    if music:
        path = folder / music
        if path.exists() and path.suffix.lower() in (".ogg", ".opus"):
            return path

    for suffix in ("*.ogg", "*.opus"):
        matches = sorted(folder.glob(suffix))
        if matches:
            return matches[0]
    return None


def export_audio(source: Path, slug: str) -> tuple[Path, str]:
    if source.suffix.lower() == ".ogg":
        dest = AUDIO_OUT / f"{slug}.ogg"
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, dest)
        return dest, "copied"

    try:
        import soundfile as sf
    except ImportError as exc:
        raise RuntimeError("soundfile is required to transcode OPUS assets into Godot-friendly WAV") from exc

    dest = AUDIO_OUT / f"{slug}.wav"
    dest.parent.mkdir(parents=True, exist_ok=True)
    audio, sample_rate = sf.read(str(source), dtype="float32", always_2d=True)
    sf.write(str(dest), audio, sample_rate, format="WAV", subtype="PCM_16")
    return dest, "transcoded_to_wav"


def build_candidates() -> list[ImportCandidate]:
    candidates: list[ImportCandidate] = []
    seen_slugs: set[str] = set()

    for source_root in SOURCE_ROOTS:
        if not source_root.exists():
            continue

        folders = [path for path in sorted(source_root.iterdir()) if path.is_dir()]
        variants = {strip_variant_suffix(path.name): path for path in folders if path.name.endswith("(GH)")}

        for folder in folders:
            if is_variant_folder(folder):
                continue

            ssc_path = find_ssc(folder)
            if ssc_path is None:
                continue

            global_tags, charts = parse_ssc(ssc_path)
            if not any(chart.get("STEPSTYPE") in SUPPORTED_STEP_TYPES for chart in charts):
                continue

            variant_folder = variants.get(folder.name)
            credit_path = find_credit_file(folder, variant_folder)
            if credit_path is None:
                print(f"skip missing credit file: {folder.relative_to(ROOT)}")
                continue
            if not music_license_is_usable(credit_path):
                print(f"skip non-redistributable or unclear music license: {folder.name}")
                continue

            audio_path = find_audio(folder, variant_folder, global_tags)
            if audio_path is None:
                print(f"skip missing supported audio: {folder.relative_to(ROOT)}")
                continue

            title = global_tags.get("TITLE", folder.name)
            slug = safe_name(title)
            if slug in seen_slugs:
                continue
            seen_slugs.add(slug)

            candidates.append(ImportCandidate(
                slug=slug,
                folder=folder,
                ssc_path=ssc_path,
                audio_path=audio_path,
                credit_path=credit_path,
                source_name=source_root.name,
                title_hint=title,
            ))

    return candidates


def read_float(value: Any, default: float) -> float:
    try:
        return float(value)
    except (TypeError, ValueError):
        return default


def import_song(candidate: ImportCandidate) -> int:
    AUDIO_OUT.mkdir(parents=True, exist_ok=True)
    CHART_OUT.mkdir(parents=True, exist_ok=True)
    LICENSE_OUT.mkdir(parents=True, exist_ok=True)

    audio_dest, audio_action = export_audio(candidate.audio_path, candidate.slug)
    shutil.copy2(candidate.credit_path, LICENSE_OUT / f"{candidate.slug}.txt")

    global_tags, charts = parse_ssc(candidate.ssc_path)
    imported = 0
    chart_name_counts: dict[str, int] = {}

    for chart in charts:
        step_type = chart.get("STEPSTYPE", "")
        if step_type not in SUPPORTED_STEP_TYPES:
            continue
        difficulty_prefix, lane_count = SUPPORTED_STEP_TYPES[step_type]

        bpms = parse_timing_pairs(chart.get("BPMS", global_tags.get("BPMS", "")))
        stops = parse_timing_pairs(chart.get("STOPS", global_tags.get("STOPS", "")))
        stops += parse_timing_pairs(chart.get("DELAYS", global_tags.get("DELAYS", "")))
        stops.sort()
        warps = parse_timing_pairs(chart.get("WARPS", global_tags.get("WARPS", "")))
        offset = read_float(chart.get("OFFSET", global_tags.get("OFFSET", "0")), 0.0)
        notes = parse_notes(chart.get("NOTES", ""), bpms, stops, offset, lane_count, warps)
        if not notes:
            continue

        difficulty = chart.get("DIFFICULTY", "Unknown")
        meter = int(read_float(chart.get("METER", chart.get("METERF", "0")), 0.0))
        chart_credit = chart.get("CREDIT", "")
        title = global_tags.get("TITLE", candidate.title_hint)
        artist = global_tags.get("ARTIST", "Unknown")
        bpm_display = int(round(bpms[0][1])) if bpms else 120
        last_note_time = max(float(note.get("end_time", note["time"])) for note in notes)
        hold_count = sum(1 for note in notes if "end_time" in note)
        duration = read_float(chart.get("LASTSECONDHINT", global_tags.get("LASTSECONDHINT", "")), last_note_time + 3.0)

        output = {
            "meta": {
                "title": title,
                "artist": artist,
                "bpm": bpm_display,
                "duration": round(max(duration, last_note_time + 1.0), 3),
                "difficulty": f"{difficulty_prefix}{difficulty} {meter}",
                "lane_count": lane_count,
                "key_mode": f"{lane_count}K",
                "audio": "res://%s" % audio_dest.relative_to(ROOT).as_posix(),
                "source": f"OutFox Serenity {candidate.source_name}",
                "source_step_type": step_type,
                "source_chart": str(candidate.ssc_path.relative_to(ROOT)),
                "source_audio": str(candidate.audio_path.relative_to(ROOT)),
                "audio_import": audio_action,
                "chart_credit": chart_credit,
                "music_license": "See docs/licenses/outfox_serenity/%s.txt" % candidate.slug,
                "chart_license": "CC BY 3.0/4.0 per OutFox Serenity submission guidelines",
                "hold_count": hold_count,
            },
            "notes": notes,
        }

        base_name = f"{candidate.slug}_{lane_count}k_{safe_name(difficulty)}_{meter}" if lane_count != 4 else f"{candidate.slug}_{safe_name(difficulty)}_{meter}"
        chart_name_counts[base_name] = chart_name_counts.get(base_name, 0) + 1
        suffix = "" if chart_name_counts[base_name] == 1 else f"_{chart_name_counts[base_name]}"
        (CHART_OUT / f"{base_name}{suffix}.json").write_text(json.dumps(output, indent=2), encoding="utf-8")
        imported += 1
        print(f"imported {title} {lane_count}K {difficulty} {meter}: {len(notes)} objects, {hold_count} holds")

    return imported


def main() -> None:
    candidates = build_candidates()
    total = 0
    for candidate in candidates:
        total += import_song(candidate)
    print(f"Imported {total} OutFox charts from {len(candidates)} songs.")


if __name__ == "__main__":
    main()
