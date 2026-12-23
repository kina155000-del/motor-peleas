#!/usr/bin/env python3
"""Build and exercise the release ZIP, including an optional Windows executable."""
from __future__ import annotations
import argparse
import importlib.util
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile
from verify_packaged_ai_memories import training_sources

ROOT = Path(__file__).resolve().parents[1]
BASE = "fusionador-memorias-ia"
SOURCES = {
    "merge_ai_memories.py": "merge_ai_memories.py",
    "FUSIONAR_MEMORIAS_IA.bat": "FUSIONAR_MEMORIAS_IA.bat",
    "FUSIONAR_MEMORIAS_IA.sh": "FUSIONAR_MEMORIAS_IA.sh",
    "FUSIONADOR_LEEME.txt": "LEEME.txt",
}


def run(*args):
    subprocess.run([str(arg) for arg in args], check=True, timeout=180)


def verify(package: Path, verify_exe: bool = False):
    with tempfile.TemporaryDirectory(prefix="fight-clash-merger-test-") as folder:
        folder = Path(folder)
        with zipfile.ZipFile(package) as archive:
            if archive.testzip() is not None:
                raise ValueError("Archivo ZIP corrupto")
            expected = {BASE + "/" + name for name in SOURCES.values()}
            entries = set(archive.namelist())
            if entries not in (expected, expected | {BASE + "/Fusionador-Memorias-IA.exe"}):
                raise ValueError(f"Contenido inesperado: {entries}")
            archive.extractall(folder)  # only our exact, enumerated file names
        tool = folder / BASE / "merge_ai_memories.py"
        command = [sys.executable, str(tool)]
        if verify_exe:
            executable = folder / BASE / "Fusionador-Memorias-IA.exe"
            if not executable.is_file():
                raise ValueError("No se empaqueto el ejecutable solicitado.")
            command = [str(executable)]
        elif os.name != "nt":
            command = ["sh", str(folder / BASE / "FUSIONAR_MEMORIAS_IA.sh")]
        run(*command, "--help")
        run(*command, "--self-test")
        if verify_exe:
            # Exercise the extracted batch launcher on Windows, not only its EXE.
            subprocess.run(["cmd.exe", "/d", "/c", "FUSIONAR_MEMORIAS_IA.bat", "--help"],
                           cwd=folder / BASE, check=True, timeout=60)
        seeds = training_sources(ROOT)

        if len(seeds) < 2:
            raise ValueError("No se encontraron memorias reales para verificar la publicacion.")
        output = folder / "resultado.json"
        run(*command, *seeds, "--output", output)
        spec = importlib.util.spec_from_file_location("merge_ai_memories", tool)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        data = module.load_memory(output)
        # Ensure the package really consumed the same real corpus, with expected bounds.
        report = {}
        expected = module.merge_memories(seeds, report)
        expected = module.validate_memory(expected, output)
        if data != expected:
            raise ValueError("La fusion del paquete no produjo el resultado esperado.")
        if report["duplicates"]:
            print(f"Copias idénticas de la memoria omitidas: {len(report['duplicates'])}")
        if len(data.get("imported_memories", {})) < len(seeds):
            raise ValueError("La fusion no registra todos los archivos de origen.")
    print("PAQUETE VERIFICADO: CLI, Tcl/Tk, fusión real y límites")


def package(output: Path, exe: Path | None):
    output.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
        for source, name in SOURCES.items():
            archive.write(ROOT / "tools" / source, f"{BASE}/{name}")
        if exe:
            with exe.open("rb") as stream:
                if stream.read(2) != b"MZ":
                    raise ValueError("El ejecutable Windows no tiene cabecera PE/MZ.")
            archive.write(exe, f"{BASE}/Fusionador-Memorias-IA.exe")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--exe", type=Path)
    parser.add_argument("--verify-exe", action="store_true", help="Run extracted Windows EXE instead of source (Windows only)")
    args = parser.parse_args()
    if args.verify_exe and os.name != "nt":
        parser.error("--verify-exe requiere Windows")
    output = args.output.resolve()
    candidate = output.with_suffix(output.suffix + ".tmp")
    try:
        package(candidate, args.exe)
        verify(candidate, args.verify_exe)
        os.replace(candidate, output)
    finally:
        candidate.unlink(missing_ok=True)
    print(output)


if __name__ == "__main__":
    main()
