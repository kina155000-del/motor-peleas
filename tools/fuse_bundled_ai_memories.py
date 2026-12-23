#!/usr/bin/env python3
"""Run the published merger CLI on every bundled training directory."""
from copy import deepcopy
from pathlib import Path
import argparse
import json
import subprocess
import sys
import tempfile

from verify_packaged_ai_memories import training_sources


def run_merger(root: Path, paths: list[Path], output: Path) -> None:
    subprocess.run([sys.executable, str(root / "tools" / "merge_ai_memories.py"),
                    *(str(path) for path in paths), "--output", str(output)], check=True)


def merge_matchup_fixture(root: Path, original: Path, output: Path) -> None:
    """Exercise v2 extended histories across shared and independent sources.

    This is a synthetic compatibility fixture, never game training data.
    """
    base = json.loads(original.read_text(encoding="utf-8"))
    key = "filo|arcano|ataque_1"
    with tempfile.TemporaryDirectory(prefix="fight-clash-cross-") as work:
        paths = []
        for name, hits, misses, score, rounds in [
            ("device-a", 3, 7, 2.0, 4), ("device-b", 8, 1, 6.0, 6)
        ]:
            data = deepcopy(base)
            data["matches"] += rounds
            data["matchup_actions"] = {key: {"hits": hits, "misses": misses, "blocks": 0,
                                            "parries": 0, "immune": 0, "hit_score_sum": score}}
            path = Path(work) / (name + ".json")
            path.write_text(json.dumps(data, allow_nan=False), encoding="utf-8")
            paths.append(path)
        # A third, independent device/snapshot has no provenance overlap.
        independent = {
            "format": "FIGHT_CLASH_AI", "version": 2, "matches": 2, "observations": 4,
            "weights": {}, "wins_by_character": {}, "neural_samples": 0, "replay_samples": [],
            "replay_seen": 0, "matchup_actions": {key: {"hits": 2, "misses": 2, "blocks": 0,
                                                        "parries": 0, "immune": 0, "hit_score_sum": 1.0}},
        }
        path = Path(work) / "independent.json"
        path.write_text(json.dumps(independent, allow_nan=False), encoding="utf-8")
        paths.append(path)
        run_merger(root, paths, output)
    result = json.loads(output.read_text(encoding="utf-8"))
    expected = {"hits": 10, "misses": 9, "blocks": 0, "parries": 0, "immune": 0, "hit_score_sum": 7.0}
    if result["matchup_actions"].get(key) != expected or result["matches"] != base["matches"] + 8:
        raise ValueError("El fusionador perdió o duplicó los resultados del enfrentamiento de prueba.")
    print("MATCHUP MERGER FIXTURE OK: combina evidencia independiente sin inflar el origen común")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--test-matchup-output", type=Path,
                        help="Genera también una memoria sintética de compatibilidad; no empaquetar en el juego.")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    paths = training_sources(root)
    if len(paths) < 2:
        print("ERROR: Se necesitan al menos dos memorias incluidas para verificar la fusión.", file=sys.stderr)
        return 1
    try:
        run_merger(root, paths, args.output)
        if args.test_matchup_output:
            merge_matchup_fixture(root, args.output, args.test_matchup_output)
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        print(f"ERROR: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
