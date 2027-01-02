#!/usr/bin/env python3
"""Create a local, privacy-conscious Comatozze troubleshooting archive."""
from __future__ import annotations

import argparse
import datetime as dt
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile

COMMANDS = [
    ("system.txt", ["uname", "-a"]),
    ("os-release.txt", ["cat", "/etc/os-release"]),
    ("memory.txt", ["free", "-h"]),
    ("storage.txt", ["df", "-hPT"]),
    ("failed-services.txt", ["systemctl", "--failed", "--no-legend", "--plain"]),
    ("packages.txt", ["pacman", "-Q"]),
    ("hardware.txt", ["lspci", "-nnk"]),
    ("doctor.json", ["comatozze-doctor", "--json"]),
]

def collect(argv: list[str]) -> str:
    if not shutil.which(argv[0]):
        return f"Unavailable: {argv[0]} is not installed.\n"
    try:
        result = subprocess.run(argv, capture_output=True, text=True,
                                timeout=15, check=False)
    except (OSError, subprocess.TimeoutExpired) as exc:
        return f"Collection failed: {exc.__class__.__name__}\n"
    body = result.stdout
    if result.stderr:
        body += "\n[stderr]\n" + result.stderr
    if result.returncode:
        body += f"\n[exit status: {result.returncode}]\n"
    return body or "(No output)\n"

def main() -> int:
    parser = argparse.ArgumentParser(
        description="Create a local troubleshooting ZIP. Nothing is uploaded or changed."
    )
    parser.add_argument("--output", type=Path,
                        help="output ZIP path (default: ~/Comatozze-Support-<timestamp>.zip)")
    args = parser.parse_args()
    stamp = dt.datetime.now().astimezone().strftime("%Y%m%d-%H%M%S")
    destination = (args.output.expanduser() if args.output else
                   Path.home() / f"Comatozze-Support-{stamp}.zip")
    destination = destination.absolute()
    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.exists():
        print(f"Refusing to overwrite existing file: {destination}", file=sys.stderr)
        return 2

    readme = (
        "Comatozze OS support bundle\n"
        f"Created: {dt.datetime.now().astimezone().isoformat()}\n\n"
        "This archive was created locally. It was not uploaded or transmitted.\n"
        "Review the contents for private information before sharing it.\n"
        "No journal, home-directory files, credentials, browser data, or network\n"
        "addresses are collected. Commands are read-only and individually bounded.\n"
    )
    try:
        with zipfile.ZipFile(destination, "x", compression=zipfile.ZIP_DEFLATED) as archive:
            archive.writestr("README.txt", readme)
            for name, command in COMMANDS:
                archive.writestr(name, collect(command))
    except (OSError, zipfile.BadZipFile) as exc:
        try:
            destination.unlink(missing_ok=True)
        except OSError:
            pass
        print(f"Could not create support bundle: {exc}", file=sys.stderr)
        return 1
    os.chmod(destination, 0o600)
    print(f"Support bundle created: {destination}")
    print("Review it before sharing; nothing was uploaded.")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
