#!/usr/bin/env python3
"""Fusionador de memorias Fight Clash: combina estadísticas, pesos y experiencia neuronal."""

from __future__ import annotations

import argparse
import json
import math
import os
from pathlib import Path
import random
import sys
import tempfile
import zipfile
import io

FORMAT = "FIGHT_CLASH_AI"
VERSION = 2
LEGACY_VERSION = 1
MAX_WEIGHT = 18.0
MAX_OBSERVATIONS = 200_000
MAX_NEURAL_SAMPLES = 2_000_000
MAX_REPLAY_SAMPLES = 12_000  # límite de salida; las entradas mayores se reducen, no se rechazan.
MAX_NEURAL_EXPERTS = 7  # se conservan los expertos con más experiencia.
MAX_MEMORY_FILE_BYTES = 1024 * 1024 * 1024
NN_INPUTS = 16
NN_HIDDEN = 12
NN_LEARNING_RATE = 0.012
DEFAULT_RECORD = {"wins": 0, "losses": 0, "draws": 0}


def finite_number(value: object) -> bool:
    return not isinstance(value, bool) and isinstance(value, (int, float)) and math.isfinite(value)


def validate_model(model: object, path: Path) -> None:
    if not isinstance(model, dict) or set(("w1", "b1", "w2", "b2")) - model.keys():
        raise ValueError(f"{path}: modelo neuronal incompleto.")
    if not isinstance(model["w1"], list) or len(model["w1"]) != NN_HIDDEN:
        raise ValueError(f"{path}: dimensión w1 incompatible.")
    if not isinstance(model["b1"], list) or len(model["b1"]) != NN_HIDDEN:
        raise ValueError(f"{path}: dimensión b1 incompatible.")
    if not isinstance(model["w2"], list) or len(model["w2"]) != NN_HIDDEN:
        raise ValueError(f"{path}: dimensión w2 incompatible.")
    for row in model["w1"]:
        if not isinstance(row, list) or len(row) != NN_INPUTS:
            raise ValueError(f"{path}: fila neuronal incompatible.")
        if any(not finite_number(v) or abs(v) > 2.5 for v in row):
            raise ValueError(f"{path}: peso neuronal inválido.")
    for values in (model["b1"], model["w2"]):
        if any(not finite_number(v) or abs(v) > 2.5 for v in values):
            raise ValueError(f"{path}: parámetro neuronal inválido.")
    if not finite_number(model["b2"]) or abs(model["b2"]) > 2.5:
        raise ValueError(f"{path}: sesgo neuronal inválido.")


def _decode_memory(raw: bytes, source: str) -> dict | None:
    try:
        data = json.loads(raw.decode("utf-8-sig"))
    except (UnicodeError, json.JSONDecodeError):
        return None
    if isinstance(data, dict) and data.get("format") == FORMAT:
        return data
    return None


def _read_memory_payload(path: Path) -> dict:
    try:
        if path.stat().st_size > MAX_MEMORY_FILE_BYTES:
            raise ValueError(f"{path}: supera el límite seguro de 1 GiB.")
        if path.suffix.lower() != ".cha":
            data = _decode_memory(path.read_bytes(), str(path))
            if data is None:
                raise ValueError(f"{path}: no contiene una memoria JSON FIGHT_CLASH_AI válida.")
            return data
        # .CHA es un contenedor ZIP. Buscamos dentro una memoria IA exportada;
        # no confundimos los archivos de personajes del paquete con memorias.
        try:
            with zipfile.ZipFile(path, "r") as archive:
                candidates = []
                total = 0
                for info in archive.infolist():
                    if info.is_dir():
                        continue
                    total += info.file_size
                    if total > MAX_MEMORY_FILE_BYTES:
                        raise ValueError(f"{path}: el contenido descomprimido supera 1 GiB.")
                    if info.filename.lower().endswith(".json") and info.file_size <= MAX_MEMORY_FILE_BYTES:
                        candidates.append(info)
                for info in candidates:
                    data = _decode_memory(archive.read(info), f"{path}:{info.filename}")
                    if data is not None:
                        return data
        except zipfile.BadZipFile as exc:
            raise ValueError(f"{path}: el .CHA no es un paquete ZIP válido.") from exc
        raise ValueError(
            f"{path}: es un paquete .CHA válido, pero no contiene una memoria de IA "
            "FIGHT_CLASH_AI. Exporta la memoria IA desde Ajustes; los paquetes de personajes "
            "no contienen entrenamiento."
        )
    except OSError as exc:
        raise ValueError(f"{path}: no se pudo leer el archivo ({exc}).") from exc


def load_memory(path: Path) -> dict:
    data = _read_memory_payload(path)
    if not isinstance(data, dict) or data.get("format") != FORMAT or data.get("version") not in (LEGACY_VERSION, VERSION):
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
        if not isinstance(key, str) or not finite_number(value):
            raise ValueError(f"{path}: peso inválido en {key!r}.")
    for key, record in records.items():
        if not isinstance(key, str) or not isinstance(record, dict):
            raise ValueError(f"{path}: registro de personaje inválido en {key!r}.")
        for field in ("wins", "losses", "draws"):
            value = record.get(field, 0)
            if isinstance(value, bool) or not isinstance(value, int) or value < 0:
                raise ValueError(f"{path}: contador {field} inválido en {key!r}.")

    samples = data.get("neural_samples", 0)
    if isinstance(samples, bool) or not isinstance(samples, int) or samples < 0:
        raise ValueError(f"{path}: contador neuronal inválido.")
    data["neural_samples"] = min(samples, MAX_NEURAL_SAMPLES)
    if "neural_model" in data:
        validate_model(data["neural_model"], path)
    experts = data.get("neural_experts", [])
    if not isinstance(experts, list) or (experts and "neural_model" not in data):
        raise ValueError(f"{path}: conjunto de redes expertas inválido.")
    for expert in experts:
        expert_samples = expert.get("samples", 0) if isinstance(expert, dict) else None
        if isinstance(expert_samples, bool) or not isinstance(expert_samples, int) or expert_samples < 0:
            raise ValueError(f"{path}: contador de red experta inválido.")
        expert["samples"] = min(expert_samples, MAX_NEURAL_SAMPLES)
        validate_model(expert.get("model"), path)
    replay = data.get("replay_samples", [])
    if not isinstance(replay, list):
        raise ValueError(f"{path}: memoria de experiencias inválida.")
    for sample in replay:
        if not isinstance(sample, dict) or not isinstance(sample.get("x"), list) or len(sample["x"]) != NN_INPUTS:
            raise ValueError(f"{path}: observación neuronal incompatible.")
        if any(not finite_number(v) or abs(v) > 2.0 for v in sample["x"]):
            raise ValueError(f"{path}: característica neuronal inválida.")
        if not finite_number(sample.get("y")) or abs(sample["y"]) > 1.0:
            raise ValueError(f"{path}: objetivo neuronal inválido.")
    # Los límites son de salida/procesamiento, no motivos para rechazar
    # memorias legítimas más grandes: reducirlas preservando lo más reciente.
    data["neural_experts"] = sorted(experts, key=lambda item: item.get("samples", 0), reverse=True)[:MAX_NEURAL_EXPERTS]
    data["replay_samples"] = replay[-MAX_REPLAY_SAMPLES:]
    return data


def train_one(model: dict, features: list[float], target: float) -> None:
    hidden = []
    for h in range(NN_HIDDEN):
        z = float(model["b1"][h])
        for i in range(NN_INPUTS):
            z += float(model["w1"][h][i]) * float(features[i])
        hidden.append(math.tanh(z))
    raw = float(model["b2"])
    for h in range(NN_HIDDEN):
        raw += float(model["w2"][h]) * hidden[h]
    prediction = math.tanh(raw)
    delta = max(-1.5, min(1.5, target - prediction)) * (1.0 - prediction * prediction)
    old_w2 = list(model["w2"])
    for h in range(NN_HIDDEN):
        grad_hidden = delta * float(old_w2[h]) * (1.0 - hidden[h] * hidden[h])
        model["w2"][h] = max(-2.5, min(2.5, float(model["w2"][h]) + NN_LEARNING_RATE * delta * hidden[h]))
        model["b1"][h] = max(-2.5, min(2.5, float(model["b1"][h]) + NN_LEARNING_RATE * grad_hidden))
        for i in range(NN_INPUTS):
            model["w1"][h][i] = max(-2.5, min(2.5, float(model["w1"][h][i]) + NN_LEARNING_RATE * grad_hidden * float(features[i])))
    model["b2"] = max(-2.5, min(2.5, float(model["b2"]) + NN_LEARNING_RATE * delta))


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
        "neural_samples": 0,
        "replay_samples": [],
    }
    for item in memories:
        for key, value in item["weights"].items():
            merged["weights"][key] = max(-MAX_WEIGHT, min(MAX_WEIGHT, merged["weights"].get(key, 0.0) + float(value)))
        for key, record in item["wins_by_character"].items():
            target = merged["wins_by_character"].setdefault(key, DEFAULT_RECORD.copy())
            for field in ("wins", "losses", "draws"):
                target[field] += record.get(field, 0)

    neural_memories = [item for item in memories if "neural_model" in item]
    if neural_memories:
        # Preservamos redes independientes como expertos: promediar sus pesos
        # puede destruirlas porque el orden de las neuronas ocultas no está alineado.
        candidates: dict[str, dict] = {}
        for item in neural_memories:
            models = [{"model": item["neural_model"], "samples": item.get("neural_samples", 0)}]
            models.extend(item.get("neural_experts", []))
            for candidate in models:
                signature = json.dumps(candidate["model"], sort_keys=True, separators=(",", ":"), allow_nan=False)
                if signature not in candidates or candidate.get("samples", 0) > candidates[signature]["samples"]:
                    candidates[signature] = {
                        "model": json.loads(json.dumps(candidate["model"])),
                        "samples": candidate.get("samples", 0),
                    }
        ordered = sorted(candidates.values(), key=lambda item: item["samples"], reverse=True)
        primary = ordered[0]
        merged["neural_model"] = primary["model"]
        merged["neural_experts"] = ordered[1:1 + MAX_NEURAL_EXPERTS]
        merged["neural_samples"] = max(item.get("neural_samples", 0) for item in neural_memories)
        replay_by_signature: dict[str, dict] = {}
        for item in memories:
            for sample in item.get("replay_samples", []):
                signature = json.dumps(sample, sort_keys=True, separators=(",", ":"), allow_nan=False)
                replay_by_signature[signature] = sample
        replay = list(replay_by_signature.values())[-MAX_REPLAY_SAMPLES:]
        merged["replay_samples"] = replay
        # Entrenamos cada experto con el conjunto de experiencias compartido.
        models_to_train = [merged["neural_model"]] + [expert["model"] for expert in merged["neural_experts"]]
        for model in models_to_train:
            for sample in replay:
                train_one(model, sample["x"], float(sample["y"]))
        # El contador es una medida conservadora de experiencia, no la suma de
        # archivos que podrían proceder de una misma rama de entrenamiento.
        merged["neural_samples"] = min(MAX_NEURAL_SAMPLES, max(merged["neural_samples"], len(replay)))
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
        filetypes=[("Memorias IA y paquetes compatibles", "*.json *.CHA"), ("Memorias JSON", "*.json"), ("Paquetes CHA", "*.CHA"), ("Todos los archivos", "*.*")],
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
        filetypes=[("Memorias Fight Clash", "*.json"), ("Todos los archivos", "*.*")],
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
        f"Observaciones: {merged['observations']}\n"
        f"Experiencias neuronales: {len(merged.get('replay_samples', []))}\n\nGuardado en:\n{output}",
        parent=root,
    )
    root.destroy()
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Fusiona memorias JSON o paquetes .CHA que contengan datos FIGHT_CLASH_AI.")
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
    print(f"Experiencias neuronales: {len(merged.get('replay_samples', []))}")
    print(f"Archivo: {output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
