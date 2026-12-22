#!/usr/bin/env python3
"""Fusionador externo de memorias Fight Clash. Solo usa la biblioteca estándar."""

from __future__ import annotations

import argparse
import json
import math
import os
from pathlib import Path
import sys
import tempfile

FORMAT = "FIGHT_CLASH_AI"
VERSION = 1
MAX_WEIGHT = 18.0
MAX_OBSERVATIONS = 200_000
DEFAULT_RECORD = {"wins": 0, "losses": 0, "draws": 0}


def load_memory(path: Path) -> dict:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise ValueError(f"{path}: no se pudo leer un JSON válido ({exc}).") from exc
    if not isinstance(data, dict) or data.get("format") != FORMAT or data.get("version") != VERSION:
        raise ValueError(f"{path}: formato o versión incompatible.")
    for field in ("observations", "matches"):
        value = data.get(field)
        if isinstance(value, bool) or not isinstance(value, int) or value < 0:
            raise ValueError(f"{path}: el campo {field} debe ser un entero no negativo.")
    weights = data.get("weights")
    records = data.get("wins_by_character")
    if not isinstance(weights, dict) or not isinstance(records, dict):
        raise ValueError(f"{path}: faltan los diccionarios weights o wins_by_character.")
    for key, value in weights.items():
        if not isinstance(key, str) or isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value):
            raise ValueError(f"{path}: peso inválido en {key!r}.")
    for key, record in records.items():
        if not isinstance(key, str) or not isinstance(record, dict):
            raise ValueError(f"{path}: registro de personaje inválido en {key!r}.")
        for field in ("wins", "losses", "draws"):
            value = record.get(field, 0)
            if isinstance(value, bool) or not isinstance(value, int) or value < 0:
                raise ValueError(f"{path}: contador {field} inválido en {key!r}.")
    return data


def merge_memories(paths: list[Path]) -> dict:
    if len(paths) < 2:
        raise ValueError("Selecciona al menos dos memorias distintas.")
    unique: list[Path] = []
    seen: set[str] = set()
    for path in paths:
        canonical = str(path.expanduser().resolve())
        if canonical not in seen:
            seen.add(canonical)
            unique.append(Path(canonical))
    if len(unique) < 2:
        raise ValueError("Los archivos seleccionados son duplicados; elige al menos dos memorias distintas.")

    memories = [load_memory(path) for path in unique]
    merged = {
        "format": FORMAT,
        "version": VERSION,
        "observations": min(MAX_OBSERVATIONS, sum(item["observations"] for item in memories)),
        "matches": sum(item["matches"] for item in memories),
        "weights": {},
        "wins_by_character": {},
    }
    for item in memories:
        for key, value in item["weights"].items():
            merged["weights"][key] = max(-MAX_WEIGHT, min(MAX_WEIGHT, merged["weights"].get(key, 0.0) + float(value)))
        for key, record in item["wins_by_character"].items():
            target = merged["wins_by_character"].setdefault(key, DEFAULT_RECORD.copy())
            for field in ("wins", "losses", "draws"):
                target[field] += record.get(field, 0)
    return merged


def write_memory(path: Path, data: dict) -> None:
    path = path.expanduser().resolve()
    path.parent.mkdir(parents=True, exist_ok=True)
    temp_name = None
    try:
        with tempfile.NamedTemporaryFile("w", encoding="utf-8", dir=path.parent, delete=False, suffix=".tmp") as temp:
            temp_name = temp.name
            json.dump(data, temp, ensure_ascii=False, indent=2, allow_nan=False)
            temp.write("\n")
            temp.flush()
            os.fsync(temp.fileno())
        os.replace(temp_name, path)
    except OSError:
        if temp_name and os.path.exists(temp_name):
            os.unlink(temp_name)
        raise


def run_gui() -> int:
    from tkinter import Tk, filedialog, messagebox

    root = Tk()
    root.withdraw()
    root.title("Fusionador de memorias - Fight Clash")
    sources = filedialog.askopenfilenames(
        parent=root,
        title="Selecciona dos o más memorias de IA",
        filetypes=[("Memorias Fight Clash", "*.json"), ("Todos los archivos", "*.*")],
    )
    if not sources:
        root.destroy()
        return 0
    try:
        source_paths = [Path(item) for item in sources]
        merged = merge_memories(source_paths)
    except (ValueError, OSError) as exc:
        messagebox.showerror("No se pudo fusionar", str(exc), parent=root)
        root.destroy()
        return 1
    destination = filedialog.asksaveasfilename(
        parent=root,
        title="Guardar memoria fusionada",
        initialfile="fight_clash_ai_merged.json",
        defaultextension=".json",
        filetypes=[("Memorias Fight Clash", "*.json")],
    )
    if not destination:
        root.destroy()
        return 0
    output = Path(destination).expanduser().resolve()
    if output in {item.expanduser().resolve() for item in source_paths}:
        messagebox.showerror("Destino no válido", "El archivo de salida no puede ser uno de los archivos de origen.", parent=root)
        root.destroy()
        return 1
    try:
        write_memory(output, merged)
    except OSError as exc:
        messagebox.showerror("Error al guardar", str(exc), parent=root)
        root.destroy()
        return 1
    messagebox.showinfo(
        "Fusión completada",
        f"Memorias combinadas: {len(set(item.expanduser().resolve() for item in source_paths))}\n"
        f"Rondas registradas: {merged['matches']}\n"
        f"Observaciones: {merged['observations']}\n\nGuardado en:\n{output}",
        parent=root,
    )
    root.destroy()
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Fusiona memorias JSON de aprendizaje de Fight Clash.")
    parser.add_argument("files", nargs="*", help="Archivos JSON de memoria")
    parser.add_argument("-o", "--output", help="Archivo JSON de salida")
    args = parser.parse_args()
    if not args.files:
        return run_gui()
    if not args.output:
        parser.error("indica --output cuando uses archivos desde la línea de comandos")
    try:
        sources = [Path(item) for item in args.files]
        output = Path(args.output).expanduser().resolve()
        if output in {item.expanduser().resolve() for item in sources}:
            raise ValueError("El archivo de salida no puede ser uno de los archivos de origen.")
        merged = merge_memories(sources)
        write_memory(output, merged)
    except (ValueError, OSError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    print(f"Memorias fusionadas: {len(sources)}")
    print(f"Rondas: {merged['matches']} | Observaciones: {merged['observations']}")
    print(f"Archivo: {output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
