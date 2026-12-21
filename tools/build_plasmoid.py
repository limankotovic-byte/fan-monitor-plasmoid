#!/usr/bin/env python3
"""Build a .plasmoid archive using only Python's standard library."""

import json
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / "package"
METADATA = json.loads((PACKAGE / "metadata.json").read_text(encoding="utf-8"))
VERSION = METADATA["KPlugin"]["Version"]
OUTPUT = ROOT / f"acer-nitro-fan-monitor-{VERSION}.plasmoid"


def main():
    with ZipFile(OUTPUT, "w", ZIP_DEFLATED) as archive:
        for path in sorted(PACKAGE.rglob("*")):
            if path.is_file() and "__pycache__" not in path.parts and path.suffix != ".pyc":
                archive.write(path, path.relative_to(ROOT).as_posix())
    with ZipFile(OUTPUT) as archive:
        bad_member = archive.testzip()
        if bad_member:
            raise SystemExit(f"Archive validation failed at {bad_member}")
    print(OUTPUT)


if __name__ == "__main__":
    main()
