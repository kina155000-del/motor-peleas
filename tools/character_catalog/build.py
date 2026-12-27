#!/usr/bin/env python3
"""Build a static Fight Clash catalogue and separate, immutable download assets.

The repository is public. Character packages are treated as inert archives:
inspect metadata, never extract or execute files, preserve original bytes.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import stat
import sys
import zipfile
from pathlib import Path, PurePosixPath
from urllib.parse import quote

API_VERSION = 1
MAX_FILE = 100 * 1024 * 1024
MAX_ENTRY = 256 * 1024 * 1024
MAX_UNPACKED = 2 * 1024**3
MAX_JSON = 16 * 1024**2
MAX_FILES = 30000
SLOTS = ("ataque_1", "ataque_2", "ataque_3", "ulti", "escudo")
ID = re.compile(r"^[a-z0-9_]{2,32}$")
SAFE_LABEL = re.compile(r"^[A-Za-z0-9_.-]+$")

class InvalidPackage(Exception):
    pass

def clean_name(path: str) -> str:
    if not path or "\\" in path or path.startswith("/") or "\x00" in path:
        raise InvalidPackage("ruta insegura dentro del archivo")
    p = PurePosixPath(path)
    if any(v in ("", ".", "..") for v in path.rstrip("/").split("/")) or p.is_absolute() or ":" in path:
        raise InvalidPackage("ruta insegura dentro del archivo")
    return path.rstrip("/")

def read_json(z, name, info):
    if name not in info or info[name].file_size > MAX_JSON:
        raise InvalidPackage(f"falta {name.rsplit('/',1)[-1]} o es demasiado grande")
    try:
        val = json.loads(z.read(info[name]).decode("utf-8-sig"))
    except (ValueError, UnicodeDecodeError, RuntimeError, zipfile.BadZipFile) as e:
        raise InvalidPackage(f"JSON inválido: {name.rsplit('/',1)[-1]}") from e
    if not isinstance(val, dict):
        raise InvalidPackage(f"JSON inválido: {name.rsplit('/',1)[-1]}")
    return val

def display_text_ok(value, limit):
    return isinstance(value,str) and bool(value.strip()) and len(value)<=limit and all(ord(c)>=32 and ord(c)!=127 for c in value)

def source_file_ok(value):
    return 5<=len(value)<=240 and not any(c in value for c in ("\\",":")) and all(
        part not in ("",".","..") and all(ord(c)>=32 and ord(c)!=127 for c in part)
        for part in value.split("/")) and Path(value).suffix.lower() in (".cha",".zip")

def inspect(path: Path) -> dict:
    if path.is_symlink() or not path.is_file():
        raise InvalidPackage("no es un archivo regular")
    size = path.stat().st_size
    if size <= 0 or size > MAX_FILE:
        raise InvalidPackage("tamaño fuera del límite del repositorio (100 MiB)")
    try:
        with zipfile.ZipFile(path) as z:
            infos = z.infolist()
            if len(infos) > MAX_FILES:
                raise InvalidPackage("demasiadas entradas")
            mapping = {}
            total = 0
            seen = set()
            for i in infos:
                n = clean_name(i.filename)
                if n in seen:
                    raise InvalidPackage("entradas duplicadas")
                seen.add(n)
                mode = i.external_attr >> 16
                if stat.S_ISLNK(mode):
                    raise InvalidPackage("enlaces simbólicos no admitidos")
                if i.flag_bits & 1 or i.compress_type not in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED):
                    raise InvalidPackage("cifrado o compresión no compatible")
                if i.file_size > MAX_ENTRY:
                    raise InvalidPackage("entrada demasiado grande")
                total += i.file_size
                if total > MAX_UNPACKED:
                    raise InvalidPackage("tamaño descomprimido excesivo")
                if not i.is_dir():
                    mapping[n] = i
            roots = [n[:-len("manifest.json")] for n in mapping if n == "manifest.json" or n.endswith("/manifest.json")]
            if "manifest.json" in mapping:
                root = ""
            elif len(roots) == 1:
                root = roots[0]
            else:
                raise InvalidPackage("falta manifest.json en raíz o carpeta principal")
            m = read_json(z, root+"manifest.json", mapping)
            c = read_json(z, root+"character.json", mapping)
            ident = m.get("id")
            if not isinstance(ident, str) or not ID.fullmatch(ident):
                raise InvalidPackage("ID de personaje inválido")
            api = m.get("api_version")
            if isinstance(api, bool) or not isinstance(api, (int, float)) or api != API_VERSION:
                raise InvalidPackage("versión API incompatible")
            ver = m.get("version")
            name = m.get("name")
            if not isinstance(ver,(str,int,float)) or isinstance(ver,bool) or not isinstance(name,str) or not display_text_ok(name.strip()[:120],120) or not display_text_ok(str(ver)[:80],80):
                raise InvalidPackage("nombre o versión inválidos")
            slots = c.get("slots")
            if not isinstance(slots,dict):
                raise InvalidPackage("faltan ranuras de ataques")
            for k in SLOTS:
                value = slots.get(k)
                if not isinstance(value,str):
                    raise InvalidPackage(f"falta {k}")
                clean_name(value)
                read_json(z, root+value, mapping)
            if not isinstance(c.get("stats"),dict):
                raise InvalidPackage("faltan estadísticas")
            # Integrity check for all original files. No extraction, no scripts.
            bad = z.testzip()
            if bad:
                raise InvalidPackage("CRC inválido, archivo dañado")
    except (zipfile.BadZipFile, RuntimeError, OSError, NotImplementedError, ValueError, OverflowError) as e:
        if isinstance(e, InvalidPackage):
            raise
        raise InvalidPackage("archivo ZIP/CHA dañado o no compatible") from e
    h = hashlib.sha256()
    with path.open("rb") as f:
        for part in iter(lambda:f.read(1024*1024), b""):
            h.update(part)
    return {"id":ident,"name":name.strip()[:120],"version":str(ver)[:80],"author":str(m.get("author",""))[:100],
            "api":int(api),"size":size,"sha256":h.hexdigest()}

def version_key(v):
    # Numeric precedence for common versions and conservative lexical fallback.
    return tuple((1,int(p)) if p.isascii() and p.isdigit() else (0,p.lower()) for p in re.findall(r"[0-9]+|[^0-9]+",re.sub(r"^[vV]","",v)))

def asset_name(meta,path):
    base=re.sub(r"[^A-Za-z0-9_.-]+","_",path.stem).strip("._")[:70] or meta["id"]
    return f"{base}-{meta['sha256'][:10]}{path.suffix.lower()}"

def build(source, website, release, repo, tag, commit, generated, index, engine_results=None):
    if not re.fullmatch(r"[\w.-]+/[\w.-]+",repo) or not SAFE_LABEL.fullmatch(tag):
        raise ValueError("invalid repository or release tag")
    website.mkdir(parents=True,exist_ok=True);release.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(index, website/"index.html")
    (website/".nojekyll").touch()
    preferred = {}
    rows=[];invalid=[];seen_hashes=set()
    for f in sorted(source.rglob("*"),key=lambda v:v.as_posix().casefold()):
        if f.suffix.lower() not in (".cha",".zip"):
            continue
        p=f.relative_to(source).as_posix()
        try:
            if not source_file_ok(p):
                raise InvalidPackage("ruta del paquete no compatible con el catálogo")
            if any(x.is_symlink() for x in [f,*f.parents] if x!=source.parent and (x==f or source in x.parents)):
                raise InvalidPackage("enlace simbólico no admitido")
            meta=inspect(f)
            if engine_results is not None:
                check=engine_results.get(p)
                if not check or not check.get('ok'):
                    raise InvalidPackage(str(check.get('error','no compatible con el motor') if check else 'no se pudo verificar con el motor')[:250])
                meta['warnings']=[str(v)[:200] for v in check.get('warnings',[])][:12]
                meta['engine_version']=str(check.get('engine_version',meta['version'][:16]))
                if not display_text_ok(meta['engine_version'],16):
                    raise InvalidPackage("versión del personaje inválida en el motor")
        except InvalidPackage as exc:
            invalid.append({"file":p[:200],"reason":str(exc)})
            continue
        if meta["sha256"] in seen_hashes:continue
        seen_hashes.add(meta["sha256"])
        meta["file"]=p
        meta["asset"]=asset_name(meta,f)
        meta["download"]=f"https://github.com/{repo}/releases/download/{tag}/{quote(meta['asset'])}"
        shutil.copyfile(f,release/meta["asset"])
        rows.append(meta)
        older=preferred.get(meta["id"])
        if older is None or (version_key(meta["version"]),meta["file"]) > (version_key(older["version"]),older["file"]):
            preferred[meta["id"]]=meta
    for m in rows:m["latest"]=preferred[m["id"]] is m
    rows.sort(key=lambda p:(p["name"].casefold(),not p["latest"],p["file"].casefold()))
    bulk=None
    if preferred:
        zip_name="FightClash-Personajes.zip"
        with zipfile.ZipFile(release/zip_name,"w",compression=zipfile.ZIP_STORED,allowZip64=True) as z:
            for k,m in sorted(preferred.items()):
                # Include one original package per ID; do not extract assets.
                z.write(release/m["asset"],k+Path(m["asset"]).suffix.lower())
        bulk={"name":zip_name,"count":len(preferred),"size":(release/zip_name).stat().st_size,
              "download":f"https://github.com/{repo}/releases/download/{tag}/{zip_name}"}
    catalog={"schema":1,"api":API_VERSION,"repository":repo,"source_commit":commit,
             "release":tag if rows else None,"generated_at":generated,"characters":rows,"invalid":invalid,"bulk":bulk}
    catalog_text=json.dumps(catalog,ensure_ascii=False,indent=2)+"\n"
    (website/"catalog.json").write_text(catalog_text,encoding="utf-8")
    (release/"catalog.json").write_text(catalog_text,encoding="utf-8")
    if rows:
        with (release/"SHA256SUMS.txt").open("w",encoding="utf-8") as out:
            for p in sorted(release.iterdir()):
                if p.name=="SHA256SUMS.txt" or not p.is_file():continue
                h=hashlib.sha256()
                with p.open("rb") as f:
                    for b in iter(lambda:f.read(1024*1024),b""):h.update(b)
                out.write(f"{h.hexdigest()}  {p.name}\n")
    return catalog

def main():
    p=argparse.ArgumentParser();p.add_argument("--source",type=Path,required=True);p.add_argument("--website",type=Path,required=True)
    p.add_argument("--release",type=Path,required=True);p.add_argument("--repository",required=True);p.add_argument("--tag",required=True)
    p.add_argument("--commit",default="local");p.add_argument("--generated",default="");p.add_argument("--index",type=Path,required=True);p.add_argument("--engine-results",type=Path)
    a=p.parse_args();results=None
    if a.engine_results:
        rows=json.loads(a.engine_results.read_text(encoding="utf-8"));results={v["file"]:v for v in rows}
    catalog=build(a.source,a.website,a.release,a.repository,a.tag,a.commit,a.generated,a.index,results)
    print(f"CATALOG OK: {len(catalog['characters'])} archivos válidos, {len(catalog['invalid'])} rechazados, {catalog['bulk']['count'] if catalog['bulk'] else 0} personajes en el paquete.")
    for row in catalog["invalid"]:print(f"AVISO: {row['file']}: {row['reason']}")
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"],"a",encoding="utf-8") as f:f.write(f"has_packages={'true' if catalog['bulk'] else 'false'}\n")
if __name__=="__main__":main()
