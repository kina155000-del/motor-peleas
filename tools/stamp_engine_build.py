"""Stamp per-edition run numbers into the actual exported Godot resource pack."""
import json, os, pathlib, re, sys
kind = sys.argv[1]
if kind not in ("normal", "bundle", "web"):
    raise SystemExit("Invalid build kind")
number = int(os.environ["GITHUB_RUN_NUMBER"])
sha = os.environ["GITHUB_SHA"]
assert 0 < number < 2**31 and re.fullmatch("[0-9a-f]{40}",sha)
pathlib.Path("engine_build.json").write_text(json.dumps({"schema":1,"kind":kind,"number":number,"commit":sha})+"\n",encoding="utf-8")
