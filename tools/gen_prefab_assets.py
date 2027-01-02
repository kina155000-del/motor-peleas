#!/usr/bin/env python3
"""Genera assets (retratos, sprites, skins, sonidos) de Cronos, Titán, Sellador, Operador y Metamorfo.
No toca a Palito ni a los personajes con assets ya hechos a mano."""
import sys, os, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_assets as G, gen_characters as C
ROOT = C.ROOT
G.PITCH.update({"sellador": 1.1, "operador": 0.75, "metamorfo": 0.95})
G.ALT_SKINS.update({"sellador": [("ambar", "Ámbar", "#ffb86b")]})
# Cronos y Titán: retrato + sprites + skins + sonidos
for cid, color, name in (("cronos", "#c9a0ff", "Cronos"), ("titan", "#7fb2ff", "Titán")):
    base = os.path.join(ROOT, "characters", cid)
    C.make_portrait(os.path.join(base, "assets", "portraits", "profile.png"), name, color)
    G.add_assets(base, cid, color)
# Sellador, Operador, Metamorfo: solo sonidos + retrato (su dibujo es propio)
for cid, color, name in (("sellador", "#c58bff", "Sellador"), ("operador", "#b7a66a", "Operador"), ("metamorfo", "#56d6b2", "Metamorfo")):
    base = os.path.join(ROOT, "characters", cid)
    p = os.path.join(base, "character.json")
    cj = json.load(open(p, encoding="utf-8"))
    # Sellador 2.x conserva los dibujos y sonidos finales aprobados.
    manifest_path = os.path.join(base, "manifest.json")
    if cid == "sellador" and os.path.isfile(manifest_path):
        major = str(json.load(open(manifest_path, encoding="utf-8")).get("version", "")).split(".")[0]
        if major.isdigit() and int(major) >= 2:
            refs = [cj.get("portrait", "")]
            for skin in cj.get("skins", []):
                refs.append(skin.get("portrait", ""))
                for group in ("sprites", "attacks", "projectiles", "props", "effects"):
                    refs.extend(a["file"] for a in skin.get(group, {}).values() if isinstance(a, dict) and a.get("file"))
            for value in cj.get("sounds", {}).values():
                refs.extend(value if isinstance(value, list) else [value])
            missing = [rel for rel in refs if rel and not os.path.isfile(os.path.join(base, rel))]
            if missing:
                raise FileNotFoundError("Sellador remaster incompleto: " + ", ".join(missing))
            print("Se conservan los recursos del Sellador integrado remasterizado.")
            continue
    if not os.path.exists(os.path.join(base, "assets", "portraits", "profile.png")):
        C.make_portrait(os.path.join(base, "assets", "portraits", "profile.png"), name, color)
    cj["sounds"] = G.make_sounds(base, G.PITCH[cid], lambda ev: "ogg", {})
    json.dump(cj, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=2); open(p, "a").write("\n")
