#!/usr/bin/env python3
"""Índice de una APK para actualizaciones incrementales.

Uso: make_update_index.py APK SALIDA.json "Nombre del preset"
"""
import hashlib
import json
import re
import struct
import sys
import zipfile
from pathlib import Path

# Partes que solo se pueden cambiar instalando la APK completa.
NATIVE = re.compile(r"^(lib/|res/|resources\.arsc$|classes\d*\.dex$|assets/project\.binary$|assets/scripts/patch_boot\.)")


def preset_options(text: str, name: str) -> str:
    """Opciones de exportación (permisos, paquete...) sin el número de versión."""
    blocks = re.split(r"(?m)^\[preset\.(\d+)(\.options)?\]\s*$", text)
    sections = {(blocks[i], bool(blocks[i + 1])): blocks[i + 2] for i in range(1, len(blocks), 3)}
    for (number, options), body in sections.items():
        if not options and f'name="{name}"' in body.splitlines():
            lines = sections[(number, True)].splitlines()
            return "\n".join(x for x in lines if x and not x.startswith("version/"))
    raise SystemExit("Preset no encontrado: " + name)


def build_index(apk: Path, options: str) -> dict:
    files, shell = {}, hashlib.sha256(options.encode())
    with zipfile.ZipFile(apk) as archive, apk.open("rb") as raw:
        build = json.loads(archive.read("assets/engine_build.json"))
        for info in sorted(archive.infolist(), key=lambda i: i.filename):
            name = info.filename
            if info.is_dir():
                continue
            if NATIVE.match(name):
                shell.update(f"{name}\0{info.CRC}\0{info.file_size}\n".encode())
            if not name.startswith("assets/") or name in ("assets/_cl_", "assets/project.binary"):
                continue
            if info.compress_type not in (0, 8):
                raise SystemExit("Compresión no admitida: " + name)
            raw.seek(info.header_offset)
            header = raw.read(30)
            if header[:4] != b"PK\x03\x04":
                raise SystemExit("Cabecera ZIP inválida: " + name)
            name_len, extra_len = struct.unpack("<HH", header[26:30])
            offset = info.header_offset + 30 + name_len + extra_len
            files[name[len("assets/"):]] = [hashlib.md5(archive.read(info)).hexdigest(), info.file_size,
                                            offset, info.compress_size, info.compress_type, info.CRC]
    return {"schema": 1, "number": build["number"], "commit": build["commit"],
            "shell": shell.hexdigest(), "files": files}


def main() -> None:
    apk, out, preset = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
    options = preset_options(Path("export_presets.cfg").read_text(encoding="utf-8"), preset)
    index = build_index(apk, options)
    out.write_text(json.dumps(index, separators=(",", ":")), encoding="utf-8")
    print(f"{out}: {len(index['files'])} archivos, shell {index['shell'][:12]}")


if __name__ == "__main__":
    main()
