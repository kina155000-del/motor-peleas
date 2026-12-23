#!/usr/bin/env python3
"""Fail the build if packaged Android training data differs from the repository."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import zipfile


SEED_FOLDERS = ("memorias ia", "entrenamiento IA", "entrenamiento IAM")


def training_sources(root: Path) -> list[Path]:
    sources = []
    for directory in SEED_FOLDERS:
        folder = root / directory
        if not folder.is_dir():
            continue
        sources.extend(p for p in folder.rglob("*") if p.is_file() and p.suffix.lower() == ".json"
                       and not any(part.startswith(".") for part in p.relative_to(folder).parts))
    return sorted(sources, key=lambda p: p.relative_to(root).as_posix())


def verify(root: Path, apk: Path) -> None:
    sources = training_sources(root)
    if not sources:
        raise ValueError("No se encontraron memorias de entrenamiento en las carpetas admitidas.")
    with zipfile.ZipFile(apk) as archive:
        members = archive.namelist()
        for source in sources:
            relative = source.relative_to(root).as_posix()
            raw = source.read_bytes()
            data = json.loads(raw.decode("utf-8-sig"))
            if not isinstance(data, dict) or data.get("format") != "FIGHT_CLASH_AI":
                raise ValueError(f"Archivo de entrenamiento incompatible: {relative}")
            name = f"assets/{relative}"
            if members.count(name) != 1:
                raise ValueError(f"Falta o está duplicada en {apk.name}: {relative}")
            info = archive.getinfo(name)
            if info.file_size != len(raw):
                raise ValueError(f"Tamaño incorrecto en {apk.name}: {relative}")
            expected = hashlib.sha256(raw).digest()
            actual = hashlib.sha256()
            with archive.open(info) as file:
                for chunk in iter(lambda: file.read(128 * 1024), b""):
                    actual.update(chunk)
            if actual.digest() != expected:
                raise ValueError(f"Contenido incorrecto en {apk.name}: {relative}")
            print(f"PASS {relative}")
    print(f"AI MEMORIES PACKAGED OK: {apk.name}, {len(sources)} memorias íntegras")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path, nargs="+")
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1])
    args = parser.parse_args()
    try:
        for apk in args.apk:
            verify(args.root.resolve(), apk)
    except (OSError, ValueError, UnicodeError, zipfile.BadZipFile) as error:
        print(f"ERROR: {error}")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
