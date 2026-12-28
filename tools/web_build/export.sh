#!/usr/bin/env bash
# Standalone Web export. No changes to the catalog's root index.html.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
OUT="${1:-$ROOT/build/web-release}"
OUT="$(realpath -m "$OUT")"
mkdir -p "$OUT"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/site"
cd "$ROOT"
"$GODOT_BIN" --version | tee "$OUT/godot-version.log"
grep -q '^4\.4\.1' "$OUT/godot-version.log"
# Use the same deterministic builtin asset generation as the native builds.
python3 tools/gen_characters.py
if [ -n "${GITHUB_RUN_NUMBER:-}" ] && [ -n "${GITHUB_SHA:-}" ]; then python3 tools/stamp_engine_build.py web; fi
timeout -k 15s 300s "$GODOT_BIN" --headless --path . --import 2>&1 | tee "$OUT/import.log"
if grep -E 'SCRIPT ERROR|Parse Error' "$OUT/import.log"; then exit 1; fi
timeout -k 15s 300s "$GODOT_BIN" --headless --path . --export-release Web "$STAGE/site/index.html" 2>&1 | tee "$OUT/export.log"
if grep -E 'SCRIPT ERROR|Parse Error|Failed to export|Export failed' "$OUT/export.log"; then exit 1; fi
for f in index.html index.js index.wasm index.pck; do test -s "$STAGE/site/$f"; done
# Godot generates the browser and mobile home-screen icon from config/icon.
python3 - "$ROOT/icon.png" "$STAGE/site/index.icon.png" <<'PYICON'
from PIL import Image,ImageChops,ImageStat
import sys
with Image.open(sys.argv[1]) as reference, Image.open(sys.argv[2]) as actual:
    a=actual.convert("RGBA")
    r=reference.convert("RGBA").resize(a.size,getattr(Image, "Resampling", Image).LANCZOS)
    plates=[]
    for im in [a,r]:
        plate=Image.new("RGBA",im.size,(0,0,0,255));plate.alpha_composite(im);plates.append(plate.convert("RGB"))
    if max(ImageStat.Stat(ImageChops.difference(*plates)).rms)>15:
        raise ValueError("El favicon Web no coincide con el escudo de Fight Clash")
print("WEB ICON OK")
PYICON

cp "$ROOT/tools/web_build/fc-engine-sw.js" "$ROOT/tools/web_build/fc-engine-web.js" "$STAGE/site/"
python3 - "$STAGE/site/index.html" <<'PYHTML'
from pathlib import Path
import sys
p=Path(sys.argv[1])
s=p.read_text()
assert "</head>" in s
p.write_text(s.replace("</head>",'<script src="fc-engine-web.js"></script>\n</head>',1),encoding="utf-8")
PYHTML
cp "$ROOT/docs/WEB_BUILD.md" "$STAGE/site/LEEME.md"
cp "$ROOT/assets/fonts/DejaVu-LICENSE.txt" "$STAGE/site/DejaVu-LICENSE.txt"
python3 - "$STAGE/site" "$OUT" <<'PY'
from pathlib import Path
import sys,zipfile,hashlib
site,dist=map(Path,sys.argv[1:])
assert (site/"index.wasm").open("rb").read(4)==b"\x00asm"
assert (site/"index.pck").open("rb").read(4)==b"GDPC"
html=(site/"index.html").read_text()
assert "index.js" in html and "index.pck" in html
assert "const GODOT_THREADS_ENABLED = false;" in html
archive=dist/"FightClash-Web.zip"
with zipfile.ZipFile(archive,"w",zipfile.ZIP_DEFLATED,compresslevel=6) as z:
    for f in sorted(site.iterdir()):
        if f.is_file():z.write(f,f.name)
with zipfile.ZipFile(archive) as z:
    assert z.testzip() is None
    assert {"index.html","index.js","index.wasm","index.pck","LEEME.md","fc-engine-sw.js","fc-engine-web.js"} <= set(z.namelist())
digest=hashlib.sha256(archive.read_bytes()).hexdigest()
(dist/"FightClash-Web.zip.sha256").write_text(f"{digest}  {archive.name}\n")
print(f"WEB EXPORT OK: {archive} ({archive.stat().st_size} bytes) SHA-256 {digest}")
PY
