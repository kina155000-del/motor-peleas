#!/usr/bin/env python3
"""Prepare a read-only catalog for the optional full edition using the real engine.

Original archives are copied byte-for-byte; never extract their contents.
The normal edition ignores this catalog; the full edition has its own feature
and Android package IDs so installing it does not replace the standard app.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path
from zipfile import ZipFile, ZIP_STORED
from build import inspect, InvalidPackage, version_key

MANIFEST = "manifest.json"
PACK_SUFFIX = ".cha.jet"  # Godot native Android/AAPT unconditionally store .jet; bytes remain CHA ZIP
FEATURE = "bundled_roster"
NATIVE = {"Android", "Android Low-End", "Android TV", "Fire TV", "Windows Desktop", "Linux"}


def digest(path: Path) -> str:
    with path.open("rb") as f:
        h = hashlib.sha256()
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def scan(source: Path):
    rows, rejected = [], []
    for path in sorted(source.rglob("*"), key=lambda p: p.as_posix().casefold()):
        if path.suffix.lower() not in (".cha", ".zip"):
            continue
        rel = path.relative_to(source).as_posix()
        try:
            if any(p.is_symlink() for p in (path, *path.parents) if p == source or source in p.parents):
                raise InvalidPackage("enlace simbólico")
            row = inspect(path)
            row["file"] = rel
            rows.append(row)
        except InvalidPackage as exc:
            rejected.append({"file": rel, "reason": str(exc)})
    return rows, rejected


def select(rows, checks, rejected):
    chosen = {}
    for row in rows:
        checked = checks.get(row["file"], {})
        if not checked.get("ok"):
            rejected.append({"file": row["file"], "reason": str(checked.get("error", "sin validación del motor"))[:350]})
            continue
        row = dict(row, warnings=checked.get("warnings", [])[:20])
        old = chosen.get(row["id"])
        if old is None or (version_key(row["version"]), row["file"]) > (version_key(old["version"]), old["file"]):
            chosen[row["id"]] = row
    return [dict(chosen[k],version=str(checks[chosen[k]["file"]].get("engine_version",chosen[k]["version"][:16]))) for k in sorted(chosen)]


def prepare(root: Path, source: Path, engine: str, commit: str):
    rows, rejected = scan(source)
    if not rows:
        raise ValueError("No hay paquetes estructuralmente válidos para una edición completa.")
    with tempfile.TemporaryDirectory(prefix="fightclash-bundle-") as temp:
        t = Path(temp)
        inp, out = t/"input.json", t/"result.json"
        inp.write_text(json.dumps({"characters": rows}), encoding="utf-8")
        env = os.environ.copy()
        env.update({"CATALOG_INPUT": str(inp), "CATALOG_OUTPUT": str(out), "CATALOG_INDEX_DIR": str(t/"indexes"),
                    "CATALOG_SOURCE": str(source), "XDG_DATA_HOME": str(t/"data"),
                    "XDG_CONFIG_HOME": str(t/"config"), "XDG_CACHE_HOME": str(t/"cache")})
        # Absolute binary or executable in PATH, no shell. Capture output to
        # reject script errors even if Godot exits zero.
        r = subprocess.run([engine, "--headless", "--path", str(root),
                            "res://tests/catalog_import_probe.tscn"], env=env,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=600)
        print(r.stdout)
        if r.returncode or "CATALOG IMPORT OK" not in r.stdout or re.search(r"SCRIPT ERROR|Parse Error", r.stdout):
            raise ValueError("El importador real no terminó correctamente.")
        checks = {v["file"]: v for v in json.loads(out.read_text(encoding="utf-8"))}
        chosen = select(rows, checks, rejected)
        if not chosen:
            raise ValueError("Ningún personaje del catálogo es compatible con el motor.")
        output = root/"bundled_characters"
        if output.exists():
            if output.is_symlink() or not (output/MANIFEST).is_file():
                raise ValueError("El destino existente no es un catálogo generado.")
            shutil.rmtree(output)
        output.mkdir()
        for row in chosen:
            path = source / row["file"]
            dest = output/(row["id"]+PACK_SUFFIX)
            shutil.copyfile(path, dest)
            if digest(dest) != row["sha256"]:
                raise ValueError(f"El archivo cambió durante la copia: {row['file']}")
            index = t/"indexes"/(row["sha256"]+".fci")
            index_dest = output/(row["id"]+".fci")
            if not index.is_file() or not 0 < index.stat().st_size <= 32*1024*1024:
                raise ValueError(f"Índice de inicio inválido: {row['file']}")
            shutil.copyfile(index, index_dest)
            row["startup_index_sha256"] = digest(index_dest)
            if row["startup_index_sha256"] != checks[row["file"]].get("index_sha256"):
                raise ValueError(f"Índice modificado: {row['file']}")
        manifest = {"schema": 1, "commit": commit, "characters": chosen, "rejected": rejected}
        (output/MANIFEST).write_text(json.dumps(manifest, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
        print(f"BUNDLE PREPARED: {len(chosen)} characters; {len(rejected)} rejected")
        for row in rejected:
            print(f"WARNING: {row['file']}: {row['reason']}")
        return manifest


def modify_presets(path: Path):
    """Change only the native preset sections, preserving all optimization flags."""
    text = path.read_text(encoding="utf-8")
    sections = re.split(r"(?=^\[preset\.\d+\](?:\r?\n|$))", text, flags=re.M)
    found = set()
    for i, section in enumerate(sections):
        m = re.search(r'^name="([^"]+)"$', section, re.M)
        if not m or m[1] not in NATIVE:
            continue
        found.add(m[1])
        def append(field, value):
            def sub(match):
                vals = [v for v in match[1].split(",") if v]
                if value not in vals:
                    vals.append(value)
                return f'{field}="{",".join(vals)}"'
            nonlocal section
            section, count = re.subn(rf'^{re.escape(field)}="([^"]*)"$', sub, section, count=1, flags=re.M)
            if count != 1:
                raise ValueError(f"Falta {field} en {m[1]}")
        append("custom_features", FEATURE)
        append("include_filter", "bundled_characters/*"+PACK_SUFFIX)
        append("include_filter", "bundled_characters/*.fci")
        # manifest.json is included by existing *.json filter; ensure not excluded.
        section = re.sub(r'^exclude_filter="([^"]*)"$',
                         lambda z: 'exclude_filter="'+",".join(v for v in z[1].split(",") if not v.startswith("bundled_characters/"))+'"',
                         section, count=1, flags=re.M)
        section = re.sub(r'^package/unique_name="([^"]+)"$',
                         lambda z: 'package/unique_name="'+(z[1] if z[1].endswith(".complete") else z[1]+".complete")+'"',section,flags=re.M)
        # Slash is a valid launcher display label (not a filename).
        label_suffix = " / Personajes cargados"
        section = re.sub(r'^package/name="([^"]+)"$',
                         lambda z: 'package/name="'+z[1].removesuffix(label_suffix).removesuffix(" Completo")+label_suffix+'"',section,flags=re.M)
        sections[i] = section
    if found != NATIVE:
        raise ValueError(f"Faltan presets nativos: {NATIVE-found}")
    path.write_text("".join(sections), encoding="utf-8")


def verify_apk(manifest: Path, apk: Path):
    raw = manifest.read_bytes()
    data = json.loads(raw)
    with ZipFile(apk) as z:
        names=z.namelist()
        p="assets/bundled_characters/"
        if names.count(p+MANIFEST) != 1 or z.read(p+MANIFEST) != raw:
            raise ValueError("manifiesto incluido faltante o distinto")
        expected = {p+MANIFEST}
        for row in data["characters"]:
            name = p+row["id"]+PACK_SUFFIX
            expected.add(name)
            if names.count(name)!=1 or z.getinfo(name).file_size!=row["size"]:
                raise ValueError(f"personaje faltante o duplicado: {name}")
            # All four Android exports must keep archives directly seekable.
            if z.getinfo(name).compress_type != ZIP_STORED:
                raise ValueError(f"Paquete Android doblemente comprimido: {name}")
            index_hash = row.get("startup_index_sha256")
            if index_hash:
                index_name = p+row["id"]+".fci"
                expected.add(index_name)
                if names.count(index_name) != 1 or hashlib.sha256(z.read(index_name)).hexdigest()!=index_hash:
                    raise ValueError(f"Índice de inicio faltante o modificado: {index_name}")
            h=hashlib.sha256()
            with z.open(name) as f:
                for block in iter(lambda:f.read(1024*1024),b""):
                    h.update(block)
            if h.hexdigest()!=row["sha256"]:
                raise ValueError(f"contenido modificado: {name}")
        actual={n for n in names if n.startswith(p) and not n.endswith("/")}
        if actual != expected:
            raise ValueError("archivos inesperados en el catálogo de la APK")
    print(f"BUNDLE APK OK {apk.name}: {len(data['characters'])}")


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--root",type=Path,default=Path(__file__).resolve().parents[2])
    ap.add_argument("--source",type=Path)
    ap.add_argument("--engine",default="godot")
    ap.add_argument("--commit",default=os.environ.get("GITHUB_SHA","local"))
    ap.add_argument("--verify-apk",type=Path,nargs="+")
    a=ap.parse_args()
    root=a.root.resolve()
    if a.verify_apk:
        for apk in a.verify_apk:
            verify_apk(root/"bundled_characters"/MANIFEST,apk)
    else:
        prepare(root,(a.source or root/"character-packs").resolve(),a.engine,a.commit)
        modify_presets(root/"export_presets.cfg")

if __name__=="__main__":
    main()
