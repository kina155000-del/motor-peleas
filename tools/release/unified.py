"""Publish one atomic, compact Fight Clash download menu for three tested builds."""
from __future__ import annotations
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time
from typing import NamedTuple
from urllib.parse import quote

WORKFLOWS = {"normal": ("build.yml", "build"), "bundle": ("bundled-build.yml", "bundle"),
             "web": ("web-build.yml", "web-build")}
NATIVE = {
    "FightClash.apk": "FightCha.apk",
    "FightClash-LowEnd.apk": "FightCha-lite.apk",
    "FightClash-AndroidTV.apk": "FightCha-tv.apk",
    "FightClash-FireTV.apk": "FightCha-Frt.apk",
    "FightClash-Windows.zip": "FightCha-win.zip",
    "FightClash-Linux.zip": "FightCha-lin.zip",
}
# Índices para actualizar el teléfono descargando solo lo que cambió.
INDEXES = {
    "FightClash.apk.index.json": "FightCha.apk.index.json",
    "FightClash-LowEnd.apk.index.json": "FightCha-lite.apk.index.json",
}
UTILITIES = {
    "FightClash-Character-Studio-Windows.zip": "FightCha-editor-win.zip",
    "FightClash-Audio-Studio-Windows.zip": "FightCha-audio-win.zip",
    "Fusionador-Memorias-IA.zip": "FightCha-IA-win.zip",
}
def bundle_source(name: str) -> str:
    stem, ext = name.rsplit(".", 1)
    return ("FightClash-Android" if stem == "FightClash" else stem) + "-Personajes-Cargados." + ext
def bundle_target(name: str) -> str:
    stem, ext = name.rsplit(".", 1)
    return stem + "-cha." + ext
FILES = {
    "normal": NATIVE | UTILITIES | INDEXES,
    "bundle": {bundle_source(k): bundle_target(v) for k, v in NATIVE.items()}
              | {"Catalogo-Incluido.json": "Catalogo-Incluido.json"},
    "web": {"FightClash-Web.zip": "FightCha-web.zip"},
}
CHECKSUM_FILES = {"normal": "SHA256SUMS.txt", "bundle": "SHA256SUMS.txt", "web": "FightClash-Web.zip.sha256"}
SHA_RE = re.compile(r"^[0-9a-f]{40}$")
DIGEST_RE = re.compile(r"^[0-9a-f]{64}$")

class Run(NamedTuple):
    sha: str
    number: int
    id: int
    created_at: str
    tag: str

def digest(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()

def parse_sums(raw: str) -> dict[str, str]:
    """Only simple basename checksums (no traversal, absolute paths or duplicates)."""
    values = {}
    for line in raw.splitlines():
        m = re.fullmatch(r"([0-9a-f]{64}) [ *]([A-Za-z0-9_.-]+)", line)
        if not m or m[2] in values or m[2] in (".", ".."):
            raise ValueError("Lista de SHA-256 inválida o duplicada")
        values[m[2]] = m[1]
    if not values:
        raise ValueError("No hay checksums")
    return values

def validate_catalog(path: Path, sha: str, source_files: dict[str, int] | None = None) -> tuple[int, int]:
    obj = json.loads(path.read_text(encoding="utf8"))
    if obj.get("schema") != 1 or obj.get("commit") != sha:
        raise ValueError("El manifiesto incluido corresponde a otro commit")
    chars, rejected = obj.get("characters"), obj.get("rejected")
    if not isinstance(chars, list) or not isinstance(rejected, list):
        raise ValueError("Manifiesto incluido inválido")
    if not chars and (source_files is None or source_files or rejected):
        raise ValueError("Manifiesto incluido vacío para un catálogo no vacío")
    ids = set()
    for c in chars:
        ident = c.get("id")
        if not isinstance(ident, str) or not ident or ident in ids or not DIGEST_RE.fullmatch(str(c.get("sha256"))):
            raise ValueError("Personaje sin identidad/hash válido o duplicado")
        if not DIGEST_RE.fullmatch(str(c.get("startup_index_sha256"))) or type(c.get("size")) != int or c["size"] <= 0:
            raise ValueError("Índice de personaje inválido")
        if source_files is not None:
            source_name = c.get("file")
            if not isinstance(source_name, str) or source_files.get(source_name) != c["size"]:
                raise ValueError("Personaje ausente o de tamaño diferente en el commit: " + str(source_name))
        ids.add(ident)
    return len(chars), len(rejected)

class GitHub:
    def __init__(self, repo: str):
        self.repo = repo
    def gh(self, *args: str, missing: bool = False) -> str | None:
        p = subprocess.run(["gh", *args], text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        if p.returncode:
            if missing and ("HTTP 404" in p.stderr or "release not found" in p.stderr.lower()):
                return None
            raise RuntimeError(f"gh {args[0]}: {p.stderr.strip()}")
        return p.stdout
    def api(self, endpoint: str, *args: str, missing: bool = False):
        result = self.gh("api", f"repos/{self.repo}/{endpoint}", *args, missing=missing)
        return json.loads(result) if result is not None else None
    def tag_sha(self, tag: str) -> str | None:
        data = self.api("git/ref/tags/" + quote(tag, safe=""), missing=True)
        if data is None:
            return None
        obj = data["object"]
        for _ in range(3):
            if obj["type"] != "tag":
                break
            obj = self.api("git/tags/" + obj["sha"])["object"]
        if obj["type"] != "commit" or not SHA_RE.fullmatch(obj["sha"]):
            raise ValueError("Etiqueta inválida: " + tag)
        return obj["sha"]
    def release(self, tag: str):
        result = self.api("releases/tags/" + quote(tag, safe=""), missing=True)
        if result is not None or not tag.startswith("release-"):
            return result
        # Some GitHub instances expose unpublished drafts only via the
        # authenticated release listing, not through the by-tag endpoint.
        for page in range(1, 11):
            releases = self.api(f"releases?per_page=100&page={page}")
            for rel in releases:
                if rel["tag_name"] == tag:
                    return rel
            if len(releases) < 100:
                break
        return None
    def ancestor(self, older: str, newer: str) -> bool:
        if older == newer:
            return True
        return self.api(f"compare/{older}...{newer}")["status"] == "ahead"
    def catalog_files(self, sha: str) -> dict[str, int]:
        """Inspect only the character-packs tree of the exact source commit."""
        commit = self.api("git/commits/" + sha)
        root = self.api("git/trees/" + commit["tree"]["sha"])
        if root["truncated"]:
            raise ValueError("Árbol raíz truncado; no se puede demostrar catálogo vacío")
        folder = next((entry for entry in root["tree"] if entry["path"] == "character-packs"), None)
        if folder is None:
            return {}
        if folder["type"] != "tree":
            raise ValueError("character-packs no es una carpeta")
        subtree = self.api("git/trees/" + folder["sha"] + "?recursive=1")
        if subtree["truncated"]:
            raise ValueError("Árbol del catálogo truncado")
        return {row["path"]: row["size"] for row in subtree["tree"]
                if row["type"] == "blob" and row["path"].lower().endswith((".cha", ".zip"))}
    def main_sha(self) -> str:
        sha = self.api("git/ref/heads/main")["object"]["sha"]
        if not SHA_RE.fullmatch(sha):
            raise ValueError("SHA de main inválido")
        return sha
    def latest(self):
        return self.api("releases/latest", missing=True)
    def runs(self, workflow: str, prefix: str) -> list[Run]:
        # List all recent successful runs. The API limits pages; 50 builds
        # covers normal concurrent updates while keeping requests bounded.
        values = self.api(f"actions/workflows/{workflow}/runs?branch=main&status=success&per_page=50")["workflow_runs"]
        result = []
        for row in values:
            sha = row.get("head_sha", "")
            if (row.get("head_branch") != "main" or row.get("conclusion") != "success"
                    or row.get("event") not in ("push", "workflow_dispatch")
                    or row.get("head_repository", {}).get("full_name") != self.repo
                    or not SHA_RE.fullmatch(sha)):
                continue
            number = row["run_number"]
            result.append(Run(sha, number, row["id"], row["created_at"], f"{prefix}-{number}"))
        return result

def assets_of(release) -> dict:
    return {x["name"]: x for x in release["assets"]}

def archive_ok(gh: GitHub, run: Run, kind: str) -> bool:
    rel = gh.release(run.tag)
    if rel is None or rel["draft"] or rel["prerelease"]:
        return False
    if gh.tag_sha(run.tag) != run.sha:
        raise ValueError("Etiqueta de archivo no coincide: " + run.tag)
    available = assets_of(rel)
    return all(name in available and available[name]["size"] > 0
               for name in [*FILES[kind], CHECKSUM_FILES[kind]])

def select_triple(gh: GitHub, latest_sha: str | None, main: str):
    rows = {kind: gh.runs(*spec) for kind, spec in WORKFLOWS.items()}
    # A truly empty character-packs folder has no bundled build. Allow a
    # normal+web release only after checking the exact Git tree, not just a
    # missing/failing bundle workflow. Never silently drop a nonempty roster.
    candidates = {r.sha for r in rows["normal"]} & {r.sha for r in rows["web"]}
    normal_date = {r.sha: max(s.created_at for s in rows["normal"] if s.sha == r.sha) for r in rows["normal"]}
    # Search all candidates, not only the latest event. Manual reruns can be
    # created later than newer commits, so ancestry (below) establishes order.
    valid = []
    for sha in sorted(candidates, key=normal_date.get, reverse=True):
        if not gh.ancestor(sha, main) or (latest_sha and not gh.ancestor(latest_sha, sha)):
            continue
        triple = {}
        for kind, group in rows.items():
            for r in sorted((x for x in group if x.sha == sha), key=lambda x: x.number, reverse=True):
                if archive_ok(gh, r, kind):
                    triple[kind] = r
                    break
        complete = len(triple) == len(WORKFLOWS)
        empty_catalog = ("normal" in triple and "web" in triple and "bundle" not in triple
                         and not gh.catalog_files(sha))
        if complete or empty_catalog:
            if not valid or gh.ancestor(valid[0]["normal"].sha, sha):
                valid = [triple]
            # A main-head triple cannot be improved upon by an older run.
            if sha == main:
                return triple
    return valid[0] if valid else None

def download_archive(gh: GitHub, run: Run, kind: str, work: Path, output: Path) -> list[dict]:
    source = work / kind
    source.mkdir()
    checksum_name = CHECKSUM_FILES[kind]
    names = [*FILES[kind], checksum_name]
    # Exact literal filenames only. Never extract or execute any artifact.
    patterns = [item for name in names for item in ("--pattern", name)]
    gh.gh("release", "download", run.tag, "--repo", gh.repo, "--dir", str(source), *patterns)
    checksums = parse_sums((source / checksum_name).read_text(encoding="utf8"))
    metadata = assets_of(gh.release(run.tag))
    # Match release metadata as well as the release's checksum manifest.
    expected_sum_digest = metadata[checksum_name].get("digest")
    if expected_sum_digest and expected_sum_digest != "sha256:" + digest(source / checksum_name):
        raise ValueError("SHA-256 remoto de los checksums no coincide")
    result = []
    for old, new in FILES[kind].items():
        p = source / old
        if not p.is_file() or p.stat().st_size <= 0:
            raise ValueError("Archivo faltante/vacío: " + old)
        checksum = digest(p)
        if checksums.get(old) != checksum:
            raise ValueError("SHA-256 no coincide: " + old)
        remote = metadata[old]
        if p.stat().st_size != remote["size"] or (remote.get("digest") and remote["digest"] != "sha256:" + checksum):
            raise ValueError("El archivo descargado no coincide con los datos de GitHub: " + old)
        target = output / new
        if target.exists():
            raise ValueError("Nombre de destino duplicado")
        size = p.stat().st_size
        # Move bytes, do not transcode or recompress.
        shutil.move(str(p), str(target))
        result.append({"name": new, "source_name": old, "source_tag": run.tag,
                       "sha256": checksum, "size": size})
    return result

def public_assets_ok(release, expected: dict[str, tuple[str, int]]) -> bool:
    actual = assets_of(release)
    if set(actual) != set(expected):
        return False
    for name, (sha, size) in expected.items():
        a = actual[name]
        if a["size"] != size or a.get("state", "uploaded") != "uploaded":
            return False
        # GitHub returns SHA-256 digest for modern uploaded assets.
        if a.get("digest") and a["digest"] != "sha256:" + sha:
            return False
    return True

def wait_release(gh: GitHub, tag: str, sha: str, *, draft: bool,
                 checks: dict[str, tuple[str, int]] | None = None,
                 release_id: int | None = None):
    """Wait only for GitHub read visibility; never retry a mutating operation."""
    for delay in (0, 5, 10, 20, 40):
        if delay:
            time.sleep(delay)
        try:
            release = gh.release(tag)
            tagged = gh.tag_sha(tag)
        except RuntimeError:
            # API transport/5xx may be transient. Fail closed after bounded
            # retries rather than assuming the release is still a draft.
            continue
        if tagged is not None and tagged != sha:
            raise ValueError("La etiqueta dejó de apuntar al commit esperado")
        if release is None or tagged is None:
            continue
        if release["tag_name"] != tag or release.get("prerelease"):
            raise ValueError("Publicación inesperada")
        if release_id is not None and release.get("id") != release_id:
            raise ValueError("Cambió la identidad de la publicación")
        if draft and release["draft"] is not True:
            raise ValueError("La publicación ya es pública; no se modifica")
        if release["draft"] is not draft:
            continue
        if checks is not None and not public_assets_ok(release, checks):
            # A successful upload may not immediately expose every asset or
            # its final digest. Never re-upload or promote before exact checks.
            continue
        if not draft:
            try:
                latest = gh.latest()
            except RuntimeError:
                continue
            if latest is None or latest["tag_name"] != tag:
                continue
        return release
    if draft and checks is None:
        raise ValueError("No hay borrador seguro para cargar")
    if draft:
        raise ValueError("El borrador no contiene todos los archivos íntegros")
    raise ValueError("Verificación final de publicación incompleta")

def safe_to_promote(gh: GitHub, sha: str) -> bool:
    if not gh.ancestor(sha, gh.main_sha()):
        return False
    latest = gh.latest()
    if latest is None:
        return True
    latest_sha = gh.tag_sha(latest["tag_name"])
    return latest_sha is not None and gh.ancestor(latest_sha, sha)

def publish(gh: GitHub, triple: dict[str, Run]):
    sha = triple["normal"].sha
    if "normal" not in triple or "web" not in triple or any(r.sha != sha for r in triple.values()):
        raise ValueError("Intento de mezclar commits o publicar sin versión normal/Web")
    source_files = gh.catalog_files(sha)
    if "bundle" not in triple and source_files:
        raise ValueError("Faltan variantes con personajes para un catálogo no vacío")
    tag = "release-" + str(triple["normal"].number)
    if not safe_to_promote(gh, sha):
        print("Compilación anterior; no se cambia el menú vigente.")
        return
    latest = gh.latest()
    if latest and latest["tag_name"] == tag:
        # The promoted release is immutable, never overwrite live assets.
        if gh.tag_sha(tag) != sha:
            raise ValueError("Etiqueta de publicación incorrecta")
        print(f"{tag} ya es la publicación vigente.")
        return
    existing = gh.release(tag)
    if existing is not None and not existing["draft"]:
        # A completed archive might exist if a later commit was promoted.
        # Do not mutate or promote an old/partially verified public release.
        print(f"{tag} ya publicado; no se sobrescribe.")
        return
    with tempfile.TemporaryDirectory(prefix="unified-release-") as temp:
        work = Path(temp)
        output = work / "out"
        output.mkdir()
        files = []
        for kind, run in triple.items():
            files.extend(download_archive(gh, run, kind, work, output))
        if "bundle" not in triple:
            # This is not a fake bundle: the manifest documents an empty source
            # tree, and no -cha binaries are advertised until there are packs.
            (output / "Catalogo-Incluido.json").write_text(json.dumps({
                "schema": 1, "commit": sha, "characters": [], "rejected": []
            }, ensure_ascii=False, indent=2)+"\n", encoding="utf8")
        n_chars, rejected = validate_catalog(output / "Catalogo-Incluido.json", sha, source_files)
        provenance = {
            "schema": 1, "commit": sha,
            "source_runs": {k: {"tag": v.tag, "run_id": v.id} for k, v in triple.items()},
            "included_characters": n_chars, "rejected_characters": rejected,
            "files": sorted(files, key=lambda a: a["name"]),
        }
        (output / "Compilacion.json").write_text(json.dumps(provenance, indent=2, ensure_ascii=False)+"\n", encoding="utf8")
        checks = {p.name: (digest(p), p.stat().st_size) for p in sorted(output.iterdir())}
        (output / "SHA256SUMS.txt").write_text("".join(f"{h}  {n}\n" for n,(h,_) in checks.items()), encoding="utf8")
        p = output / "SHA256SUMS.txt"
        checks[p.name] = (digest(p), p.stat().st_size)
        if not safe_to_promote(gh, sha):
            print("Compilación superada durante la descarga; no se publica.")
            return
        tagged = gh.tag_sha(tag)
        if tagged is None:
            gh.api("git/refs", "--method", "POST", "-f", f"ref=refs/tags/{tag}", "-f", f"sha={sha}")
        if gh.tag_sha(tag) != sha:
            raise ValueError("Etiqueta unificada no corresponde a los archivos")
        notes = work / "notes.md"
        rows = [
            (f"Fight Clash — las seis plataformas, en un solo menú. **{n_chars} personajes incluidos** en las variantes `-cha`."
             if n_chars else "Fight Clash — todas las plataformas en un solo menú. El catálogo de este commit está vacío; no hay variantes `-cha`."),
            "", "| Plataforma | Normal | Con personajes |", "|---|---|---|",
            "| Android | FightCha.apk | FightCha-cha.apk |",
            "| Android ligero | FightCha-lite.apk | FightCha-lite-cha.apk |",
            "| Android TV / Google TV | FightCha-tv.apk | FightCha-tv-cha.apk |",
            "| Fire TV Stick | FightCha-Frt.apk | FightCha-Frt-cha.apk |",
            "| Windows | FightCha-win.zip | FightCha-win-cha.zip |",
            "| Linux | FightCha-lin.zip | FightCha-lin-cha.zip |",
            "", "Web (HTML): `FightCha-web.zip` (extraer y servir por HTTPS o localhost).",
            "Incluye también Character Studio, Audio Studio y fusionador IA para Windows.",
            "", "Las APK normales y las variantes con personajes se pueden instalar en paralelo.",
            f"Commit exacto: `{sha}`. Paquetes rechazados: {rejected}.",
            "Descargas históricas: " + ", ".join(f"[{v.tag}](https://github.com/{gh.repo}/releases/tag/{v.tag})" for v in triple.values()),
            "<!-- FIGHTCLASH_UPDATE_V1 " + json.dumps({"schema": 1, "commit": sha, "runs": {k: v.number for k, v in triple.items()}, "files": {name: {"sha256": h, "size": n} for name, (h, n) in checks.items() if name.startswith("FightCha")}}, separators=(",", ":")) + " -->",
        ]
        if not n_chars:
            rows = [line.replace(" | FightCha-cha.apk |", " | Sin catálogo |")
                        .replace(" | FightCha-lite-cha.apk |", " | Sin catálogo |")
                        .replace(" | FightCha-tv-cha.apk |", " | Sin catálogo |")
                        .replace(" | FightCha-Frt-cha.apk |", " | Sin catálogo |")
                        .replace(" | FightCha-win-cha.zip |", " | Sin catálogo |")
                        .replace(" | FightCha-lin-cha.zip |", " | Sin catálogo |")
                    for line in rows if "variantes con personajes se pueden instalar" not in line]
        notes.write_text("\n".join(rows)+"\n", encoding="utf8")
        # Refresh after the potentially long downloads. Create at most once;
        # the read-only visibility retry must not create a second release.
        current = gh.release(tag)
        if current is not None:
            if existing is not None and current.get("id") != existing.get("id"):
                raise ValueError("Cambió la identidad de la publicación")
            existing = current
        if existing is None:
            gh.gh("release", "create", tag, "--repo", gh.repo, "--verify-tag",
                  "--draft", "--latest=false", "--title", f"Fight Clash · compilación {triple['normal'].number}",
                  "--notes-file", str(notes))
        # GitHub's by-tag and listing APIs can briefly hide a just-created
        # draft. Wait for the exact commit and draft state before any upload.
        draft = wait_release(gh, tag, sha, draft=True,
                             release_id=existing.get("id") if existing else None)
        draft_id = draft.get("id")
        gh.gh("release", "upload", tag, "--repo", gh.repo, "--clobber",
              *(str(output / name) for name in sorted(checks)))
        draft = wait_release(gh, tag, sha, draft=True, checks=checks,
                             release_id=draft_id)
        # Older GitHub clients/instances may omit asset digest. Verify actual
        # downloaded bytes in that case, not merely filename/length.
        missing_digest = [n for n,a in assets_of(draft).items() if not a.get("digest")]
        if missing_digest:
            verify = work / "verify"
            verify.mkdir()
            patterns = [item for n in missing_digest for item in ("--pattern", n)]
            gh.gh("release", "download", tag, "--repo", gh.repo, "--dir", str(verify), *patterns)
            for n in missing_digest:
                if digest(verify / n) != checks[n][0]:
                    raise ValueError("Hash remoto diferente: "+n)
        # Re-check immediately before promotion, including after a potentially
        # long roundtrip download when asset digests are absent.
        wait_release(gh, tag, sha, draft=True, checks=checks,
                     release_id=draft_id)
        if not safe_to_promote(gh, sha):
            print("Publicación superada durante la carga; borrador conservado sin publicar.")
            return
        gh.gh("release", "edit", tag, "--repo", gh.repo, "--draft=false", "--latest",
              "--notes-file", str(notes))
        wait_release(gh, tag, sha, draft=False, checks=checks,
                     release_id=draft_id)
        print(f"RELEASE OK: {tag}; {len(checks)} archivos; {n_chars} personajes; {sha}")

def main():
    gh = GitHub(os.environ["GITHUB_REPOSITORY"])
    # A release may be briefly invisible in REST immediately after the source
    # workflow completes. Re-check rather than losing the final completion
    # event to eventual consistency; workflow_dispatch is a manual retry.
    for wait in (0, 20, 40, 60):
        if wait:
            time.sleep(wait)
        latest = gh.latest()
        latest_sha = gh.tag_sha(latest["tag_name"]) if latest else None
        main_sha = gh.main_sha()
        triple = select_triple(gh, latest_sha, main_sha)
        if triple:
            tag = "release-" + str(triple["normal"].number)
            if not latest or latest["tag_name"] != tag or triple["normal"].sha == main_sha:
                publish(gh, triple)
                return
        if latest_sha == main_sha and latest and latest["tag_name"].startswith("release-"):
            print("El menú del commit actual ya está publicado.")
            return
    print("Todavía no hay todas las compilaciones publicadas para un mismo commit vigente.")

if __name__ == "__main__":
    main()
