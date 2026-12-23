#!/usr/bin/env python3
"""Fusionador de memorias Fight Clash: combina estadísticas, pesos y experiencia neuronal."""

from __future__ import annotations

import argparse
import json
import math
import os
from pathlib import Path
import hashlib
import stat
import re
import sys
import tempfile
import zipfile

FORMAT = "FIGHT_CLASH_AI"
VERSION = 2
LEGACY_VERSION = 1
MAX_WEIGHT = 18.0
MAX_OBSERVATIONS = 200_000
MAX_NEURAL_SAMPLES = 2_000_000
MAX_REPLAY_SAMPLES = 12_000  # límite de salida; las entradas mayores se reducen, no se rechazan.
MAX_NEURAL_EXPERTS = 7  # se conservan los expertos con más experiencia.
MAX_MEMORY_FILE_BYTES = 64 * 1024 * 1024
MAX_ARCHIVE_BYTES = 256 * 1024 * 1024
MAX_ARCHIVE_ENTRIES = 4096
MAX_SAFE_COUNT = 2**53 - 1
MAX_IMPORT_HASHES = 4096
NN_INPUTS = 16
NN_HIDDEN = 12
DEFAULT_RECORD = {"wins": 0, "losses": 0, "draws": 0}
MAX_MATCHUP_ACTIONS = 32768
ACTION_COUNTS = ("hits", "blocks", "parries", "immune", "misses")


def finite_number(value: object) -> bool:
    try:
        return not isinstance(value, bool) and isinstance(value, (int, float)) and math.isfinite(value)
    except OverflowError:
        return False


def normalized_count(value: object, label: str) -> int:
    # Godot 4 JSON numbers are floats even when semantically integers.
    if not finite_number(value) or value < 0 or value > MAX_SAFE_COUNT or int(value) != value:
        raise ValueError(f"{label}: debe ser un entero no negativo de precisión segura.")
    return int(value)


def _json_bytes(value: object) -> bytes:
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"), allow_nan=False).encode("utf-8")


def _unique_pairs(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"clave JSON duplicada: {key!r}")
        result[key] = value
    return result


def _reject_constant(name):
    raise ValueError(f"constante JSON no válida: {name}")


def normalized_model(model: dict) -> dict:
    # Ignore unknown metadata in model identity; preserve exact parameters.
    return {"w1": [[float(v) for v in row] for row in model["w1"]],
            "b1": [float(v) for v in model["b1"]], "w2": [float(v) for v in model["w2"]],
            "b2": float(model["b2"])}


def normalized_replay(sample: dict) -> dict:
    return {"x": [float(v) for v in sample["x"]], "y": float(sample["y"])}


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
        data = json.loads(raw.decode("utf-8-sig"), object_pairs_hook=_unique_pairs, parse_constant=_reject_constant)
    except (UnicodeError, ValueError, RecursionError) as exc:
        raise ValueError(f"{source}: JSON ilegible o inválido ({exc}).") from exc
    if isinstance(data, dict) and data.get("format") == FORMAT:
        return data
    return None


def _safe_member(info: zipfile.ZipInfo, path: Path) -> str:
    name = info.filename.replace("\\", "/")
    parts = name.rstrip("/").split("/")
    if not parts or any(part in ("", ".", "..") for part in parts) or ":" in parts[0]:
        raise ValueError(f"{path}: ruta no segura dentro del paquete.")
    if stat.S_ISLNK(info.external_attr >> 16) or info.flag_bits & 1:
        raise ValueError(f"{path}: enlace simbólico o entrada cifrada no admitida.")
    return name.casefold().rstrip("/")


def _read_memory_payload(path: Path) -> dict:
    try:
        if not path.is_file():
            raise ValueError(f"{path}: no es un archivo de memoria.")
        if path.suffix.lower() != ".cha":
            with path.open("rb") as stream:
                raw = stream.read(MAX_MEMORY_FILE_BYTES + 1)
            if len(raw) > MAX_MEMORY_FILE_BYTES:
                raise ValueError(f"{path}: supera el límite seguro de 64 MiB.")
            data = _decode_memory(raw, str(path))
            if data is None:
                raise ValueError(f"{path}: no contiene una memoria JSON FIGHT_CLASH_AI válida.")
            return data
        if path.stat().st_size > MAX_ARCHIVE_BYTES:
            raise ValueError(f"{path}: paquete demasiado grande (256 MiB).")
        # Nunca extraemos entradas: se leen en memoria de forma acotada.
        try:
            with zipfile.ZipFile(path, "r") as archive:
                infos = archive.infolist()
                if len(infos) > MAX_ARCHIVE_ENTRIES:
                    raise ValueError(f"{path}: demasiadas entradas ZIP.")
                names = set()
                total = 0
                memories = []
                for info in infos:
                    name = _safe_member(info, path)
                    if name in names:
                        raise ValueError(f"{path}: nombre duplicado dentro del paquete.")
                    names.add(name)
                    if info.is_dir():
                        continue
                    total += info.file_size
                    if total > MAX_ARCHIVE_BYTES:
                        raise ValueError(f"{path}: el contenido descomprimido supera 256 MiB.")
                    if not name.endswith(".json"):
                        continue
                    if info.file_size > MAX_MEMORY_FILE_BYTES:
                        raise ValueError(f"{path}:{info.filename}: JSON demasiado grande.")
                    with archive.open(info) as stream:
                        raw = stream.read(MAX_MEMORY_FILE_BYTES + 1)
                    if len(raw) > MAX_MEMORY_FILE_BYTES:
                        raise ValueError(f"{path}:{info.filename}: JSON demasiado grande.")
                    data = _decode_memory(raw, f"{path}:{info.filename}")
                    if data is not None:
                        memories.append(data)
                if len(memories) > 1:
                    fingerprints = {_json_bytes(data) for data in memories}
                    if len(fingerprints) > 1:
                        raise ValueError(f"{path}: contiene varias memorias IA distintas; guarda cada JSON por separado.")
                if memories:
                    return memories[0]
        except (zipfile.BadZipFile, NotImplementedError, RuntimeError, EOFError) as exc:
            raise ValueError(f"{path}: paquete ZIP corrupto o no compatible ({exc}).") from exc
        raise ValueError(f"{path}: es un paquete .CHA válido, pero no contiene una memoria de IA "
                         "FIGHT_CLASH_AI. Exporta la memoria IA desde Ajustes; los paquetes de personajes "
                         "no contienen entrenamiento.")
    except OSError as exc:
        raise ValueError(f"{path}: no se pudo leer el archivo ({exc}).") from exc


def validate_memory(data: dict, path: Path, trim: bool = True) -> dict:
    if not isinstance(data, dict) or data.get("format") != FORMAT:
        raise ValueError(f"{path}: formato incompatible.")
    version = normalized_count(data.get("version"), f"{path}: versión")
    if version not in (LEGACY_VERSION, VERSION):
        raise ValueError(f"{path}: versión incompatible.")
    result = {"format": FORMAT, "version": version}
    for field in ("observations", "matches"):
        result[field] = normalized_count(data.get(field), f"{path}: campo {field}")
    weights = data.get("weights")
    records = data.get("wins_by_character")
    if not isinstance(weights, dict) or not isinstance(records, dict):
        raise ValueError(f"{path}: faltan los diccionarios weights o wins_by_character.")
    result["weights"] = {}
    for key, value in weights.items():
        if not isinstance(key, str) or not finite_number(value):
            raise ValueError(f"{path}: peso inválido en {key!r}.")
        result["weights"][key] = float(value)
    result["wins_by_character"] = {}
    for key, record in records.items():
        if not isinstance(key, str) or not isinstance(record, dict):
            raise ValueError(f"{path}: registro de personaje inválido en {key!r}.")
        result["wins_by_character"][key] = {field: normalized_count(record.get(field, 0), f"{path}: contador {field} en {key!r}") for field in DEFAULT_RECORD}
    samples = normalized_count(data.get("neural_samples", 0), f"{path}: contador neuronal")
    result["neural_samples"] = min(samples, MAX_NEURAL_SAMPLES)
    if "neural_model" in data:
        validate_model(data["neural_model"], path)
        result["neural_model"] = normalized_model(data["neural_model"])
    experts = data.get("neural_experts", [])
    if not isinstance(experts, list) or (experts and "neural_model" not in data):
        raise ValueError(f"{path}: conjunto de redes expertas inválido.")
    result["neural_experts"] = []
    for expert in experts:
        if not isinstance(expert, dict):
            raise ValueError(f"{path}: red experta inválida.")
        count = normalized_count(expert.get("samples", 0), f"{path}: contador de red experta")
        validate_model(expert.get("model"), path)
        result["neural_experts"].append({"samples": min(count, MAX_NEURAL_SAMPLES), "model": normalized_model(expert["model"])})
    if "neural_model" in result:
        inferred_count = max(0, result["neural_samples"] - sum(item["samples"] for item in result["neural_experts"])) if result["neural_experts"] else result["neural_samples"]
        primary_samples = normalized_count(data.get("neural_model_samples", inferred_count), f"{path}: contador del modelo principal")
        if primary_samples > samples:
            raise ValueError(f"{path}: contador del modelo principal supera el total neuronal.")
        result["neural_model_samples"] = min(result["neural_samples"], primary_samples)
    replay = data.get("replay_samples", [])
    if not isinstance(replay, list):
        raise ValueError(f"{path}: memoria de experiencias inválida.")
    result["replay_samples"] = []
    for sample in replay:
        if not isinstance(sample, dict) or not isinstance(sample.get("x"), list) or len(sample["x"]) != NN_INPUTS:
            raise ValueError(f"{path}: observación neuronal incompatible.")
        if any(not finite_number(v) or abs(v) > 2.0 for v in sample["x"]):
            raise ValueError(f"{path}: característica neuronal inválida.")
        if not finite_number(sample.get("y")) or abs(sample["y"]) > 1.0:
            raise ValueError(f"{path}: objetivo neuronal inválido.")
        result["replay_samples"].append(normalized_replay(sample))
    result["replay_seen"] = normalized_count(
        data.get("replay_seen", max(samples, len(replay))),
        f"{path}: contador histórico de experiencias")
    if result["replay_seen"] < len(replay):
        raise ValueError(f"{path}: contador histórico menor que las experiencias guardadas.")
    matchups = data.get("matchup_actions", {})
    if not isinstance(matchups, dict) or len(matchups) > MAX_MATCHUP_ACTIONS:
        raise ValueError(f"{path}: historial de enfrentamientos inválido.")
    result["matchup_actions"] = {}
    for key, record in matchups.items():
        if not isinstance(key, str) or len(key) > 512 or len(key.split("|")) != 3 or not all(key.split("|")) or not isinstance(record, dict):
            raise ValueError(f"{path}: historial de acción inválido.")
        normalized = {field: normalized_count(record.get(field), f"{path}: {key}, {field}") for field in ACTION_COUNTS}
        if sum(normalized.values()) > MAX_SAFE_COUNT:
            raise ValueError(f"{path}: historial de acción supera la precisión segura.")
        score = record.get("hit_score_sum")
        if not finite_number(score) or not 0 <= score <= normalized["hits"]:
            raise ValueError(f"{path}: puntuación de impactos inválida en {key!r}.")
        normalized["hit_score_sum"] = float(score)
        result["matchup_actions"][key] = normalized
    lineage = data.get("imported_memories", {})
    if not isinstance(lineage, dict) or len(lineage) > MAX_IMPORT_HASHES or any(
        not isinstance(key, str) or not re.fullmatch(r"[0-9a-f]{64}", key) or value is not True
        for key, value in lineage.items()
    ):
        raise ValueError(f"{path}: historial de procedencia de memorias inválido.")
    if lineage:
        result["imported_memories"] = dict(sorted(lineage.items()))
    if "tournament" in data and not isinstance(data["tournament"], dict):
        raise ValueError(f"{path}: torneo incompatible.")
    if trim:
        result["neural_experts"] = sorted(result["neural_experts"], key=lambda item: item["samples"], reverse=True)[:MAX_NEURAL_EXPERTS]
        if len(result["replay_samples"]) > MAX_REPLAY_SAMPLES:
            result["replay_samples"] = _balanced_replay([result])
    return result


def load_memory(path: Path, trim: bool = True) -> dict:
    return validate_memory(_read_memory_payload(path), path, trim)


def _uniform_replay(rows: list[dict]):
    # Content-based priority is reproducible and does not favour any
    # recorded position. Include timeline endpoints to retain coverage.
    if not rows:
        return
    yield rows[0]
    if len(rows) == 1:
        return
    yield rows[-1]
    for sample in sorted(rows[1:-1], key=lambda row: hashlib.sha256(_json_bytes(row)).digest()):
        yield sample


def _balanced_replay(memories: list[dict]) -> list[dict]:
    # Round-robin queuing prevents the last file consuming the entire capacity.
    # Uniform content priority retains old, middle and recent samples.
    queues = [_uniform_replay(item["replay_samples"]) for item in memories]
    seen = set()
    chosen = []
    while queues and len(chosen) < MAX_REPLAY_SAMPLES:
        active = []
        for queue in queues:
            for sample in queue:
                key = (tuple(sample["x"]), sample["y"])
                if key in seen:
                    continue
                seen.add(key)
                chosen.append(sample)
                active.append(queue)
                break
            if len(chosen) >= MAX_REPLAY_SAMPLES:
                break
        queues = active
    return chosen


def expand_sources(paths: list[Path], output: Path | None = None) -> list[Path]:
    result = []
    for path in paths:
        path = path.expanduser().resolve()
        if path.is_dir():
            result.extend(candidate for candidate in sorted(path.rglob("*"))
                          if candidate.is_file() and candidate.suffix.lower() in (".json", ".cha")
                          and (output is None or candidate.resolve() != output.resolve()))
        else:
            result.append(path)
    return result


def merge_memories(paths: list[Path], report: dict | None = None) -> dict:
    if len(paths) < 2:
        raise ValueError("Selecciona al menos dos memorias distintas.")
    unique = {}
    lineage_by_content = {}
    duplicate_paths = []
    seen_paths = set()
    for path in paths:
        path = path.expanduser().resolve()
        if path in seen_paths:
            duplicate_paths.append(str(path))
            continue
        seen_paths.add(path)
        before = path.stat()
        memory = load_memory(path, trim=False)
        # Ignore file name, formatting, version 1/2 and tournament session state.
        identity = dict(memory, version=VERSION)
        lineage = set(identity.pop("imported_memories", {}))
        digest = hashlib.sha256()
        with path.open("rb") as stream:
            for block in iter(lambda: stream.read(1024 * 1024), b""):
                digest.update(block)
        raw_hash = digest.hexdigest()
        after = path.stat()
        if (before.st_size, before.st_mtime_ns, before.st_ino) != (after.st_size, after.st_mtime_ns, after.st_ino):
            raise ValueError(f"{path}: cambió durante la lectura. Vuelve a exportar y repite la fusión.")
        lineage.add(raw_hash)
        signature = hashlib.sha256(_json_bytes(identity)).hexdigest()
        lineage_by_content.setdefault(signature, set()).update(lineage)
        if signature in unique:
            duplicate_paths.append(str(path))
            continue
        unique[signature] = (path, memory)
    if len(unique) < 2:
        raise ValueError("Los archivos seleccionados son duplicados; elige al menos dos memorias distintas.")
    # Union connected components of sources sharing any training ancestry.
    # A bridge between two groups must also join them, not count them twice.
    keys = sorted(unique)
    parents = list(range(len(keys)))

    def find(index):
        while parents[index] != index:
            parents[index] = parents[parents[index]]
            index = parents[index]
        return index

    owners = {}
    for index, signature in enumerate(keys):
        for source_hash in lineage_by_content[signature]:
            owner = owners.setdefault(source_hash, index)
            left, right = find(index), find(owner)
            if left != right:
                parents[max(left, right)] = min(left, right)
    all_lineage = set(owners)
    # El motor registra también el hash del archivo de salida al importarlo.
    if len(all_lineage) >= MAX_IMPORT_HASHES:
        raise ValueError("El historial de procedencia supera la capacidad de importación del motor.")
    # Sorting stable content identities makes the numerical/replay fusion reproducible.
    ordered_sources = [unique[key] for key in keys]
    memories = [memory for _, memory in ordered_sources]
    groups = {}
    for index, memory in enumerate(memories):
        groups.setdefault(find(index), []).append(memory)
    components = list(groups.values())
    shared_components = sum(len(group) > 1 for group in components)

    def aggregate_count(field, cap):
        return min(cap, sum(max(memory[field] for memory in group) for group in components))

    merged = {
        "format": FORMAT,
        "version": VERSION,
        "observations": aggregate_count("observations", MAX_OBSERVATIONS),
        "matches": aggregate_count("matches", MAX_SAFE_COUNT),
        "weights": {},
        "wins_by_character": {},
        "neural_samples": 0,
        "neural_experts": [],
        "replay_samples": [],
    }
    all_weights: dict[str, list[float]] = {}
    for group in components:
        group_weights: dict[str, list[float]] = {}
        group_records: dict[str, dict] = {}
        for item in group:
            for key, value in item["weights"].items():
                group_weights.setdefault(key, []).append(max(-MAX_WEIGHT, min(MAX_WEIGHT, value)))
            for key, record in item["wins_by_character"].items():
                target = group_records.setdefault(key, DEFAULT_RECORD.copy())
                for field in DEFAULT_RECORD:
                    target[field] = max(target[field], record[field])
        for key, values in group_weights.items():
            # Shared training cannot be separated exactly in aggregate v2.
            # Keep strongest agreement; conflicting signs use a bounded mean.
            if min(values) < 0 < max(values):
                value = math.fsum(values) / len(values)
            else:
                value = max(values, key=abs)
            all_weights.setdefault(key, []).append(value)
        for key, record in group_records.items():
            target = merged["wins_by_character"].setdefault(key, DEFAULT_RECORD.copy())
            for field in DEFAULT_RECORD:
                target[field] = min(MAX_SAFE_COUNT, target[field] + record[field])
    merged["weights"] = {key: max(-MAX_WEIGHT, min(MAX_WEIGHT, math.fsum(values))) for key, values in sorted(all_weights.items())}
    merged["wins_by_character"] = dict(sorted(merged["wins_by_character"].items()))

    # Keep outcome history independently from the bounded raw replay buffer.
    # Overlapping groups conservatively combine outcome counters by maxima.
    action_groups: dict[str, list[dict]] = {}
    for group in components:
        action_sources: dict[str, list[dict]] = {}
        for item in group:
            for key, record in item["matchup_actions"].items():
                action_sources.setdefault(key, []).append(record)
        for key, records in action_sources.items():
            record = {field: max(item[field] for item in records) for field in ACTION_COUNTS}
            tied = [item["hit_score_sum"] for item in records if item["hits"] == record["hits"]]
            record["hit_score_sum"] = math.fsum(tied) / len(tied)
            action_groups.setdefault(key, []).append(record)
    if len(action_groups) > MAX_MATCHUP_ACTIONS:
        raise ValueError("La fusión excede 32768 historiales de acción admitidos por el juego.")
    merged["matchup_actions"] = {}
    for key, records in sorted(action_groups.items()):
        counts = {field: sum(item[field] for item in records) for field in ACTION_COUNTS}
        score = math.fsum(item["hit_score_sum"] for item in records)
        total = sum(counts.values())
        if total > MAX_SAFE_COUNT:
            previous_hits = counts["hits"]
            counts = {field: count * MAX_SAFE_COUNT // total for field, count in counts.items()}
            score *= counts["hits"] / max(1, previous_hits)
        counts["hit_score_sum"] = min(counts["hits"], score)
        merged["matchup_actions"][key] = counts
    merged["replay_seen"] = aggregate_count("replay_seen", MAX_SAFE_COUNT)

    neural_memories = [item for item in memories if "neural_model" in item]
    candidate_count = 0
    if neural_memories:
        candidates: dict[bytes, dict] = {}
        for item in neural_memories:
            models = [{"model": item["neural_model"], "samples": item["neural_model_samples"]}] + item["neural_experts"]
            for candidate in models:
                signature = _json_bytes(candidate["model"])
                if signature not in candidates or candidate["samples"] > candidates[signature]["samples"]:
                    candidates[signature] = candidate
        candidate_count = len(candidates)
        ordered = [candidate for _, candidate in sorted(candidates.items(), key=lambda item: (-item[1]["samples"], item[0]))]
        primary = ordered[0]
        merged["neural_model"] = primary["model"]
        merged["neural_model_samples"] = primary["samples"]
        merged["neural_experts"] = ordered[1:1 + MAX_NEURAL_EXPERTS]
        # Top-level count corresponds to cumulative observations, keeping primary and experts intact.
        merged["neural_samples"] = aggregate_count("neural_samples", MAX_NEURAL_SAMPLES)
        merged["neural_model_samples"] = min(merged["neural_model_samples"], merged["neural_samples"])
    merged["replay_samples"] = _balanced_replay(memories)
    merged["replay_seen"] = max(merged["replay_seen"], len(merged["replay_samples"]))
    merged["imported_memories"] = dict.fromkeys(sorted(all_lineage), True)
    # Preserve models exactly: blindly training all experts again on already
    # observed data can distort their independent specializations.
    if report is not None:
        report.update({"sources": [str(path) for path, _ in ordered_sources],
                       "duplicates": duplicate_paths,
                       "shared_components": shared_components,
                       "independent_components": len(components),
                       "input_replay": sum(len(item["replay_samples"]) for item in memories),
                       "output_replay": len(merged["replay_samples"]), "unique_models": candidate_count,
                       "retained_models": int("neural_model" in merged) + len(merged.get("neural_experts", []))})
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
    finally:
        if temp_name and os.path.exists(temp_name):
            os.unlink(temp_name)


def run_gui() -> int:
    try:
        from tkinter import Tk, filedialog, messagebox
        root = Tk()
    except (ImportError, RuntimeError) as exc:
        print(f"ERROR: interfaz gráfica no disponible ({exc}). Usa --help para la línea de comandos.", file=sys.stderr)
        return 1
    except Exception as exc:
        # TclError when a Linux host has no display, not an unexplained traceback.
        print(f"ERROR: no se pudo abrir la interfaz ({exc}). Usa --help para la línea de comandos.", file=sys.stderr)
        return 1
    root.withdraw()
    root.title("Fusionador de memorias - Fight Clash")
    try:
        sources = filedialog.askopenfilenames(
            parent=root, title="Selecciona dos o más memorias de IA",
            filetypes=[("Memorias IA y paquetes compatibles", "*.json *.CHA *.cha"),
                       ("Memorias JSON", "*.json"), ("Paquetes CHA", "*.CHA *.cha"), ("Todos los archivos", "*.*")],
        )
        if not sources:
            return 0
        destination = filedialog.asksaveasfilename(
            parent=root, title="Guardar memoria fusionada", initialfile="fight_clash_ai_merged.json",
            defaultextension=".json", filetypes=[("Memorias Fight Clash", "*.json")],
        )
        if not destination:
            return 0
        report = {}
        try:
            source_paths = [Path(item) for item in sources]
            output = validate_output(Path(destination), source_paths)
            merged = merge_memories(source_paths, report)
            write_memory(output, merged)
        except (ValueError, OSError, RuntimeError) as exc:
            messagebox.showerror("No se pudo fusionar", str(exc), parent=root)
            return 1
        messagebox.showinfo(
            "Fusión completada",
            f"Memorias distintas: {len(report['sources'])} (duplicadas omitidas: {len(report['duplicates'])})\n"
            f"Grupos con entrenamiento compartido: {report['shared_components']} (cálculo conservador)\n"
            f"Rondas registradas: {merged['matches']}\nObservaciones: {merged['observations']}\n"
            f"Experiencias conservadas: {report['output_replay']}/{report['input_replay']}\n"
            f"Redes conservadas: {report['retained_models']}/{report['unique_models']}\n\n"
            f"Guardado en:\n{output}",
            parent=root,
        )
        return 0
    finally:
        root.destroy()


def validate_output(path: Path, sources: list[Path]) -> Path:
    output = path.expanduser().resolve()
    if output.suffix.lower() != ".json":
        raise ValueError("La salida debe ser un archivo .json.")
    for source in sources:
        source = source.expanduser().resolve()
        if output == source or (output.exists() and source.exists() and os.path.samefile(output, source)):
            raise ValueError("El archivo de salida no puede ser uno de los archivos de origen.")
    return output


def self_test() -> int:
    """Check Tcl/Tk and real written JSON, without opening a dialog."""
    try:
        import tkinter
        from tkinter import filedialog, messagebox  # PyInstaller must collect both modules
        runtime = tkinter.Tcl()
        print("Tcl:", runtime.eval("info patchlevel"))
        if sys.platform == "win32" or os.environ.get("DISPLAY"):
            window = tkinter.Tk()
            window.withdraw()
            window.update_idletasks()
            window.destroy()
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            paths = [root / "a.json", root / "b.json"]
            for count, path in enumerate(paths, 1):
                write_memory(path, {"format": FORMAT, "version": VERSION, "observations": count, "matches": count,
                                    "weights": {}, "wins_by_character": {}})
            merged = merge_memories(paths)
            output = root / "fused.json"
            write_memory(output, merged)
            if load_memory(output)["matches"] != 3:
                raise ValueError("Resultado incorrecto en la prueba de fusión.")
    except Exception as exc:
        print(f"ERROR de autoprueba: {exc}", file=sys.stderr)
        return 1
    print("SELF-TEST OK")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Fusiona memorias JSON o paquetes .CHA que contengan datos FIGHT_CLASH_AI.")
    parser.add_argument("files", nargs="*", help="Archivos de memoria o carpetas (búsqueda recursiva)")
    parser.add_argument("-o", "--output", help="Archivo JSON de salida")
    parser.add_argument("--force", action="store_true", help="Permitir reemplazar una salida existente (nunca un origen)")
    parser.add_argument("--self-test", action="store_true", help="Comprobar Tcl/Tk y una fusión real sin interfaz")
    parser.add_argument("--version", action="version", version="Fusionador Fight Clash 2.1 (formato IA v2)")
    args = parser.parse_args()
    if args.self_test:
        return self_test()
    if not args.files:
        if args.output:
            parser.error("indica al menos dos memorias o una carpeta")
        return run_gui()
    if not args.output:
        parser.error("indica --output cuando uses archivos desde la línea de comandos")
    try:
        output = Path(args.output).expanduser().resolve()
        sources = expand_sources([Path(item) for item in args.files], output)
        output = validate_output(output, sources)
        if output.exists() and not args.force:
            raise ValueError("La salida ya existe; elige otro destino o usa --force.")
        report = {}
        merged = merge_memories(sources, report)
        write_memory(output, merged)
    except (ValueError, OSError, RuntimeError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    print(f"Memorias fusionadas: {len(report['sources'])} | Duplicadas omitidas: {len(report['duplicates'])}")
    if report["shared_components"]:
        print(f"AVISO: {report['shared_components']} grupos con entrenamiento compartido; contadores conservadores, sin atribución exacta de los incrementos.")
    print(f"Rondas: {merged['matches']} | Observaciones: {merged['observations']}")
    print(f"Experiencias conservadas: {report['output_replay']}/{report['input_replay']}")
    print(f"Redes conservadas: {report['retained_models']}/{report['unique_models']}")
    print(f"Archivo: {output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
