#!/usr/bin/env python3
from __future__ import annotations

import argparse
import os
import sys
import zipfile
from datetime import datetime
from pathlib import Path

PROJECT_NAME = "PulseForge"
ROOT = Path(__file__).resolve().parents[1]
DEFAULT_BACKUP_DIR = ROOT / "builds" / "userdata"
EXCLUDED_DIRS = {"logs"}
EXCLUDED_FILES = {".DS_Store"}


def default_user_data_dir() -> Path:
    if sys.platform == "darwin":
        return Path.home() / "Library" / "Application Support" / "Godot" / "app_userdata" / PROJECT_NAME
    if sys.platform.startswith("win"):
        appdata = os.environ.get("APPDATA")
        if not appdata:
            raise RuntimeError("APPDATA is not set; pass --user-data-dir explicitly.")
        return Path(appdata) / "Godot" / "app_userdata" / PROJECT_NAME
    return Path.home() / ".local" / "share" / "godot" / "app_userdata" / PROJECT_NAME


def should_include(path: Path, root: Path) -> bool:
    rel = path.relative_to(root)
    if any(part in EXCLUDED_DIRS for part in rel.parts):
        return False
    if path.name in EXCLUDED_FILES:
        return False
    return path.is_file()


def create_backup(user_data_dir: Path, output: Path | None) -> Path:
    if not user_data_dir.exists():
        raise FileNotFoundError(f"User data folder not found: {user_data_dir}")

    if output is None:
        DEFAULT_BACKUP_DIR.mkdir(parents=True, exist_ok=True)
        timestamp = datetime.now().strftime("%Y%m%d-%H%M%S")
        output = DEFAULT_BACKUP_DIR / f"{PROJECT_NAME}-userdata-{timestamp}.zip"
    else:
        output.parent.mkdir(parents=True, exist_ok=True)

    with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        for path in sorted(user_data_dir.rglob("*")):
            if should_include(path, user_data_dir):
                archive.write(path, path.relative_to(user_data_dir))

    return output


def restore_backup(archive_path: Path, user_data_dir: Path) -> None:
    if not archive_path.exists():
        raise FileNotFoundError(f"Backup archive not found: {archive_path}")
    user_data_dir.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive_path, "r") as archive:
        archive.extractall(user_data_dir)


def main() -> None:
    parser = argparse.ArgumentParser(description="Back up or restore PulseForge user:// data.")
    subparsers = parser.add_subparsers(dest="command", required=True)

    backup_parser = subparsers.add_parser("backup", help="Create a zip archive of user songs, charts, settings, and replays.")
    backup_parser.add_argument("--user-data-dir", type=Path, default=default_user_data_dir())
    backup_parser.add_argument("--output", type=Path)

    restore_parser = subparsers.add_parser("restore", help="Restore a backup zip into this machine's user data folder.")
    restore_parser.add_argument("archive", type=Path)
    restore_parser.add_argument("--user-data-dir", type=Path, default=default_user_data_dir())

    args = parser.parse_args()
    if args.command == "backup":
        backup_path = create_backup(args.user_data_dir, args.output)
        print(backup_path)
    elif args.command == "restore":
        restore_backup(args.archive, args.user_data_dir)
        print(args.user_data_dir)


if __name__ == "__main__":
    main()
