#!/usr/bin/env python3
"""Optional per-user Linux application-menu shortcut for the portable release."""
from pathlib import Path
import os, hashlib

root=Path(__file__).resolve().parent
exe=root/"FightClash.x86_64"
icon=root/"FightClash.png"
if not exe.is_file() or not icon.is_file():
    raise SystemExit("Ejecuta este archivo desde la carpeta extraída de Fight Clash.")

def desktop_value(s):
    s=str(s)
    if "\n" in s or "\r" in s:raise ValueError("Carpeta con salto de línea no compatible")
    return s.replace("\\","\\\\")

def exec_value(s):
    # Desktop Entry uses its own escaping followed by Exec quoting.
    s=str(s).replace("%","%%")
    s=s.replace("\\","\\\\").replace('"','\\"').replace('$','\\$').replace('`','\\`')
    return desktop_value('"'+s+'"')

data=Path(os.environ.get("XDG_DATA_HOME",Path.home()/".local/share"))
entries=data/"applications";entries.mkdir(parents=True,exist_ok=True)
# Normal and complete releases installed in separate directories coexist.
suffix=hashlib.sha256(os.fsencode(str(root))).hexdigest()[:12]
target=entries/f"fightclash-{suffix}.desktop"
target.write_text(f"""[Desktop Entry]
Type=Application
Name=Fight Clash
Comment=Motor de peleas 2D
Exec={exec_value(exe)}
Icon={desktop_value(icon)}
Path={desktop_value(root)}
Terminal=false
Categories=Game;ActionGame;
StartupNotify=true
""",encoding="utf-8")
print(f"Acceso de Fight Clash creado: {target}")
