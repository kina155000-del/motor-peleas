#!/usr/bin/env python3
"""Genera los personajes integrados (res://characters) y el .CHA de ejemplo.

Uso:  python3 tools/gen_characters.py
No es necesario para jugar: sirve como referencia de cómo se define un personaje.
Requiere Pillow solo para dibujar los retratos.
"""
import json
import os
import zipfile

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")

CHARACTERS = {
    "arcano": {
        "manifest": {"id": "arcano", "name": "Arcano", "version": "1.0.0", "api_version": 1,
                     "author": "Motor de Peleas", "permissions": []},
        "character": {
            "name": "Arcano",
            "description": "Mago a distancia. Controla el espacio con proyectiles y elementos; su barrera arcana absorbe bien la magia.",
            "color": "#5aa9ff",
            "stats": {"health": 900, "speed": 5.0, "jump": 15, "energy_max": 100, "width": 56, "height": 120},
            "resistances": {"supernatural": 0.3, "physical": -0.1},
            "portrait": "assets/portraits/profile.png",
            "slots": {"ataque_1": "attacks/ataque_1.json", "ataque_2": "attacks/ataque_2.json",
                      "ataque_3": "attacks/ataque_3.json", "ulti": "attacks/ulti.json",
                      "escudo": "defenses/escudo.json"},
        },
        "files": {
            "attacks/ataque_1.json": {
                "id": "orbe_arcano", "name": "Orbe arcano", "kind": "projectile", "color": "#7fc8ff",
                "startup": 10, "active": 2, "recovery": 18, "cooldown": 12, "gain": 8,
                "damage": [{"type": "magic", "amount": 55}],
                "projectile": {"speed": 11, "lifetime": 90, "w": 36, "h": 36, "spawn_x": 50, "spawn_y": -80},
                "knockback": {"x": 3, "y": -2}, "hitstun": 16, "hitstop": 5,
                "effects": [{"type": "slow", "duration": 60, "strength": 0.25}]},
            "attacks/ataque_2.json": {
                "id": "pulso_fuego", "name": "Pulso de fuego", "kind": "melee", "color": "#ff8a3d",
                "startup": 16, "active": 6, "recovery": 26, "cooldown": 20,
                "damage": [{"type": "fire", "amount": 70}],
                "hitbox": {"x": 10, "y": -110, "w": 150, "h": 110},
                "knockback": {"x": 7, "y": -4}, "hitstun": 22,
                "effects": [{"type": "burn", "duration": 120, "strength": 3}]},
            "attacks/ataque_3.json": {
                "id": "columna_hielo", "name": "Columna de hielo", "kind": "melee", "color": "#9fe8ff",
                "startup": 12, "active": 5, "recovery": 28, "cooldown": 40,
                "damage": [{"type": "ice", "amount": 80}],
                "hitbox": {"x": 30, "y": -170, "w": 90, "h": 170},
                "knockback": {"x": 3, "y": -12}, "hitstun": 34,
                "effects": [{"type": "slow", "duration": 120, "strength": 0.4}]},
            "attacks/ulti.json": {
                "id": "rayo_arcano", "name": "Rayo arcano", "kind": "projectile", "color": "#c79bff",
                "cost": 100, "startup": 26, "active": 2, "recovery": 40, "hitstop": 16,
                "damage": [{"type": "magic", "amount": 200}, {"type": "energy", "amount": 80}],
                "projectile": {"speed": 18, "lifetime": 80, "w": 160, "h": 80, "spawn_x": 60, "spawn_y": -70, "pierce": True},
                "knockback": {"x": 14, "y": -8}, "hitstun": 48},
            "defenses/escudo.json": {
                "id": "barrera_arcana", "name": "Barrera arcana", "mitigation": 0.5,
                "mitigation_by": {"elemental": 0.85, "supernatural": 0.85},
                "parry_window": 6, "meter": 100, "regen": 0.4, "color": "#8fd3ff"},
        },
    },
    "filo": {
        "manifest": {"id": "filo", "name": "Filo", "version": "1.0.0", "api_version": 1,
                     "author": "Motor de Peleas", "permissions": []},
        "character": {
            "name": "Filo",
            "description": "Espadachín cuerpo a cuerpo. Rápido y agresivo, con cancelaciones fluidas; su guardia aguanta bien el daño físico.",
            "color": "#ff7a59",
            "stats": {"health": 1100, "speed": 5.8, "jump": 15.5, "energy_max": 100, "width": 60, "height": 125},
            "resistances": {"physical": 0.2, "fire": -0.2},
            "portrait": "assets/portraits/profile.png",
            "slots": {"ataque_1": "attacks/ataque_1.json", "ataque_2": "attacks/ataque_2.json",
                      "ataque_3": "attacks/ataque_3.json", "ulti": "attacks/ulti.json",
                      "escudo": "defenses/escudo.json"},
        },
        "files": {
            "attacks/ataque_1.json": {
                "id": "tajo_rapido", "name": "Tajo rápido", "kind": "melee", "color": "#ffd9c9",
                "startup": 5, "active": 3, "recovery": 9, "gain": 7,
                "damage": [{"type": "slash", "amount": 38}],
                "hitbox": {"x": 20, "y": -100, "w": 85, "h": 40},
                "knockback": {"x": 3, "y": -2}, "hitstun": 14, "hitstop": 4},
            "attacks/ataque_2.json": {
                "id": "estocada", "name": "Estocada", "kind": "melee", "color": "#ffe9a8",
                "startup": 9, "active": 5, "recovery": 20, "cooldown": 10, "lunge": 9,
                "damage": [{"type": "pierce", "amount": 62}],
                "hitbox": {"x": 30, "y": -90, "w": 90, "h": 30},
                "knockback": {"x": 8, "y": -3}, "hitstun": 20},
            "attacks/ataque_3.json": {
                "id": "ascendente", "name": "Ascendente", "kind": "melee", "color": "#ffb08a",
                "startup": 10, "active": 5, "recovery": 26, "cooldown": 30,
                "damage": [{"type": "slash", "amount": 70}],
                "hitbox": {"x": 10, "y": -190, "w": 90, "h": 190},
                "knockback": {"x": 2, "y": -13}, "hitstun": 32},
            "attacks/ulti.json": {
                "id": "danza_acero", "name": "Danza de acero", "kind": "melee", "color": "#ff5a3d",
                "cost": 100, "startup": 14, "active": 36, "recovery": 30, "lunge": 2.5,
                "max_hits": 5, "rehit": 7, "hitstop": 4,
                "damage": [{"type": "slash", "amount": 45}],
                "hitbox": {"x": 0, "y": -130, "w": 130, "h": 130},
                "knockback": {"x": 4, "y": -5}, "hitstun": 20},
            "defenses/escudo.json": {
                "id": "guardia_acero", "name": "Guardia de acero", "mitigation": 0.8,
                "mitigation_by": {"elemental": 0.4, "supernatural": 0.4},
                "parry_window": 8, "meter": 120, "regen": 0.35, "color": "#ffd9c9"},
        },
    },
    "ingeniero": {
        "manifest": {"id": "ingeniero", "name": "Ingeniero", "version": "1.0.0", "api_version": 1,
                     "author": "Motor de Peleas", "permissions": ["spawn"]},
        "character": {
            "name": "Ingeniero",
            "description": "Controla el campo con artefactos: torreta, mina, muro de chatarra y un dron de combate. Frágil de cerca.",
            "color": "#ffc857",
            "stats": {"health": 950, "speed": 5.2, "jump": 15, "energy_max": 100, "width": 58, "height": 122},
            "resistances": {"physical": 0.1, "electric": -0.15},
            "portrait": "assets/portraits/profile.png",
            "slots": {"ataque_1": "attacks/ataque_1.json", "ataque_2": "attacks/ataque_2.json",
                      "ataque_3": "attacks/ataque_3.json", "ulti": "attacks/ulti.json",
                      "escudo": "defenses/escudo.json"},
        },
        "files": {
            "attacks/ataque_1.json": {
                "id": "torreta", "name": "Torreta", "kind": "spawn", "color": "#ffc857",
                "startup": 14, "active": 2, "recovery": 22, "cooldown": 150, "gain": 6,
                "damage": [{"type": "pierce", "amount": 26}],
                "knockback": {"x": 2, "y": -1}, "hitstun": 10, "hitstop": 3,
                "spawn": {"entity": "turret", "x": 90, "w": 46, "h": 70, "hp": 120, "duration": 420,
                          "interval": 50, "arm": 20, "range": 650, "max_alive": 1,
                          "projectile": {"speed": 9, "lifetime": 80, "w": 20, "h": 10, "vy": 0}}},
            "attacks/ataque_2.json": {
                "id": "mina", "name": "Mina", "kind": "spawn", "color": "#ff7a3d",
                "startup": 10, "active": 2, "recovery": 16, "cooldown": 80,
                "damage": [{"type": "fire", "amount": 85}],
                "knockback": {"x": 4, "y": -11}, "hitstun": 32, "hitstop": 8,
                "effects": [{"type": "burn", "duration": 90, "strength": 2}],
                "spawn": {"entity": "trap", "x": 170, "w": 70, "h": 16, "duration": 600,
                          "arm": 25, "max_alive": 2}},
            "attacks/ataque_3.json": {
                "id": "muro_chatarra", "name": "Muro de chatarra", "kind": "spawn", "color": "#9aa5b1",
                "startup": 12, "active": 2, "recovery": 20, "cooldown": 200,
                "damage": [],
                "spawn": {"entity": "barrier", "x": 130, "w": 40, "h": 130, "hp": 260,
                          "duration": 360, "max_alive": 1}},
            "attacks/ulti.json": {
                "id": "dron_combate", "name": "Dron de combate", "kind": "spawn", "color": "#7fd6ff",
                "cost": 100, "startup": 22, "active": 2, "recovery": 30, "hitstop": 6,
                "damage": [{"type": "electric", "amount": 38}],
                "knockback": {"x": 3, "y": -4}, "hitstun": 18,
                "effects": [{"type": "slow", "duration": 40, "strength": 0.2}],
                "spawn": {"entity": "summon", "x": 80, "w": 44, "h": 60, "hp": 200, "duration": 480,
                          "interval": 30, "speed": 4.2, "max_alive": 1}},
            "defenses/escudo.json": {
                "id": "placa_blindada", "name": "Placa blindada", "mitigation": 0.65,
                "mitigation_by": {"physical": 0.8},
                "parry_window": 6, "meter": 110, "regen": 0.4, "color": "#ffe29a"},
        },
    },
}

# Ejemplo de mod: se empaqueta como samples/sombra.cha para probar la importación.
SAMPLE = {
    "sombra": {
        "manifest": {"id": "sombra", "name": "Sombra", "version": "1.0.0", "api_version": 1,
                     "author": "Ejemplo", "permissions": []},
        "character": {
            "name": "Sombra",
            "description": "Asesina veloz. Kunai a distancia, venenos y un eclipse de área. Frágil pero muy móvil.",
            "color": "#b06bff",
            "stats": {"health": 800, "speed": 6.8, "jump": 16, "energy_max": 100, "width": 52, "height": 115},
            "resistances": {"dark": 0.5, "holy": -0.3},
            "portrait": "assets/portraits/profile.png",
            "slots": {"ataque_1": "attacks/ataque_1.json", "ataque_2": "attacks/ataque_2.json",
                      "ataque_3": "attacks/ataque_3.json", "ulti": "attacks/ulti.json",
                      "escudo": "defenses/escudo.json"},
        },
        "files": {
            "attacks/ataque_1.json": {
                "id": "kunai", "name": "Kunai", "kind": "projectile", "color": "#d6c4ff",
                "startup": 7, "active": 2, "recovery": 14, "cooldown": 8,
                "damage": [{"type": "pierce", "amount": 35}],
                "projectile": {"speed": 14, "lifetime": 70, "w": 26, "h": 12, "spawn_x": 40, "spawn_y": -75},
                "knockback": {"x": 3, "y": -1}, "hitstun": 12, "hitstop": 4,
                "effects": [{"type": "bleed", "duration": 90, "strength": 2}]},
            "attacks/ataque_2.json": {
                "id": "daga_doble", "name": "Daga doble", "kind": "melee", "color": "#e3d4ff",
                "startup": 6, "active": 8, "recovery": 12, "max_hits": 2, "rehit": 4,
                "damage": [{"type": "slash", "amount": 28}],
                "hitbox": {"x": 15, "y": -95, "w": 70, "h": 40},
                "knockback": {"x": 2, "y": -2}, "hitstun": 14, "hitstop": 3},
            "attacks/ataque_3.json": {
                "id": "veneno", "name": "Filo envenenado", "kind": "melee", "color": "#7bd957",
                "startup": 12, "active": 4, "recovery": 24, "cooldown": 25,
                "damage": [{"type": "poison", "amount": 40}],
                "hitbox": {"x": 20, "y": -90, "w": 80, "h": 40},
                "knockback": {"x": 5, "y": -3}, "hitstun": 18,
                "effects": [{"type": "poison", "duration": 180, "strength": 4}]},
            "attacks/ulti.json": {
                "id": "eclipse", "name": "Eclipse", "kind": "melee", "color": "#6b2fd1",
                "cost": 100, "startup": 20, "active": 6, "recovery": 34, "hitstop": 14,
                "damage": [{"type": "dark", "amount": 220}],
                "hitbox": {"x": -150, "y": -150, "w": 300, "h": 150},
                "knockback": {"x": 8, "y": -10}, "hitstun": 50},
            "defenses/escudo.json": {
                "id": "evasion", "name": "Evasión sombría", "mitigation": 0.6,
                "parry_window": 10, "meter": 80, "regen": 0.5, "color": "#c9a8ff"},
        },
    }
}


def hex_to_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def make_portrait(path, name, color):
    size = 512
    r, g, b = hex_to_rgb(color)
    img = Image.new("RGB", (size, size))
    px = img.load()
    for y in range(size):
        t = y / (size - 1)
        for x in range(size):
            k = 0.25 + 0.5 * (1 - t)
            px[x, y] = (int(r * k * 0.5 + 12), int(g * k * 0.5 + 14), int(b * k * 0.5 + 24))
    d = ImageDraw.Draw(img)
    d.ellipse([60, 60, 452, 452], outline=(r, g, b), width=6)
    d.ellipse([196, 110, 316, 230], fill=(min(r + 50, 255), min(g + 50, 255), min(b + 50, 255)))
    d.rounded_rectangle([150, 240, 362, 470], radius=70, fill=(r, g, b))
    try:
        font = ImageFont.truetype("DejaVuSans-Bold.ttf", 120)
    except Exception:
        font = ImageFont.load_default()
    d.text((256, 350), name[0].upper(), fill=(255, 255, 255), font=font, anchor="mm")
    d.rectangle([0, 0, size - 1, size - 1], outline=(r, g, b), width=10)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)


def write_json(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")


def write_character(base, spec):
    write_json(os.path.join(base, "manifest.json"), spec["manifest"])
    write_json(os.path.join(base, "character.json"), spec["character"])
    for rel, data in spec["files"].items():
        write_json(os.path.join(base, rel), data)
    make_portrait(os.path.join(base, "assets", "portraits", "profile.png"),
                  spec["character"]["name"], spec["character"]["color"])


def zip_dir(src, dst):
    with zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED) as z:
        for folder, _, files in os.walk(src):
            for fn in sorted(files):
                full = os.path.join(folder, fn)
                z.write(full, os.path.relpath(full, src).replace(os.sep, "/"))


def preserve_committed_filo(base, cid):
    """The remastered integrated Filo ships its final hand-authored assets."""
    if cid != "filo":
        return False
    manifest_path = os.path.join(base, "manifest.json")
    if not os.path.isfile(manifest_path):
        return False
    with open(manifest_path, encoding="utf-8") as f:
        manifest = json.load(f)
    major = str(manifest.get("version", "")).split(".", 1)[0]
    if manifest.get("id") != cid or not major.isdigit() or int(major) < 2:
        return False
    with open(os.path.join(base, "character.json"), encoding="utf-8") as f:
        character = json.load(f)
    required = [character["portrait"], *character["slots"].values()]
    for skin in character["skins"]:
        required.append(skin["portrait"])
        for group in ("sprites", "attacks"):
            required.extend(asset["file"] for asset in skin[group].values())
    for value in character.get("sounds", {}).values():
        required.extend(value if isinstance(value, list) else [value])
    missing = [rel for rel in required if not os.path.isfile(os.path.join(base, rel))]
    if missing:
        raise FileNotFoundError("Filo remaster incompleto: " + ", ".join(missing))
    return True


def preserve_committed_arcano(base, cid):
    """Keep Arcano's committed anime remaster, including original audio assets."""
    if cid != "arcano":
        return False
    manifest_path = os.path.join(base, "manifest.json")
    if not os.path.isfile(manifest_path):
        return False
    with open(manifest_path, encoding="utf-8") as f:
        manifest = json.load(f)
    major = str(manifest.get("version", "")).split(".", 1)[0]
    if manifest.get("id") != cid or not major.isdigit() or int(major) < 2:
        return False
    with open(os.path.join(base, "character.json"), encoding="utf-8") as f:
        character = json.load(f)

    # Fail closed for an incomplete remaster rather than silently redrawing it.
    expected_skins = {"default", "hielo", "eclipse"}
    skins = character["skins"]
    if len(skins) != len(expected_skins) or {skin["id"] for skin in skins} != expected_skins:
        raise ValueError("Arcano remaster: deben estar presentes sus tres skins")
    if set(character["slots"]) != {"ataque_1", "ataque_2", "ataque_3", "ulti", "escudo"}:
        raise ValueError("Arcano remaster: ranuras de combate incompletas")
    root = os.path.realpath(base)
    assets = {}
    def require(rel, frames=None):
        if not isinstance(rel, str) or not rel or os.path.isabs(rel):
            raise ValueError("Arcano remaster: ruta de recurso inválida")
        full = os.path.realpath(os.path.join(root, rel))
        if os.path.commonpath((root, full)) != root or not os.path.isfile(full) or os.path.getsize(full) <= 0:
            raise FileNotFoundError("Arcano remaster incompleto: " + rel)
        if frames is not None:
            if not isinstance(frames, int) or isinstance(frames, bool) or frames < 1:
                raise ValueError("Arcano remaster: número de cuadros inválido " + rel)
            if rel in assets and assets[rel] != frames:
                raise ValueError("Arcano remaster: cuadros contradictorios " + rel)
            assets[rel] = frames

    require(character["portrait"], 1)
    for slot in character["slots"].values():
        require(slot)
    groups = {
        "sprites": {"idle", "walk", "air", "guard", "hit", "ko"},
        "attacks": {"ataque_1", "ataque_2", "ataque_3", "ulti"},
        "projectiles": {"ataque_1", "ulti"},
        "props": {"shield"},
    }
    for skin in skins:
        require(skin["portrait"], 1)
        for group, expected in groups.items():
            spec = skin.get(group, {})
            if not expected.issubset(spec):
                raise ValueError("Arcano remaster: grupo incompleto " + skin["id"] + "/" + group)
            for asset in spec.values():
                require(asset["file"], asset["frames"])
    if not character.get("sounds") or not character.get("music"):
        raise ValueError("Arcano remaster: no se debe perder el audio original")
    for value in character["sounds"].values():
        for rel in value if isinstance(value, list) else [value]:
            require(rel)
    require(character["music"])
    for rel, frames in assets.items():
        with Image.open(os.path.join(root, rel)) as image:
            w, h = image.size
            if w < frames or h < 1 or w % frames or w > 16384 or h > 16384:
                raise ValueError("Arcano remaster: hoja mal alineada " + rel)
            image.verify()
    return True


if __name__ == "__main__":
    import gen_assets   # skins, sprites, sonidos y música de ejemplo (ver tools/gen_assets.py)
    for cid, spec in CHARACTERS.items():
        base = os.path.join(ROOT, "characters", cid)
        if preserve_committed_filo(base, cid):
            print("Se conservan los recursos del Filo integrado remasterizado.")
            continue
        if preserve_committed_arcano(base, cid):
            print("Se conservan los recursos del Arcano integrado remasterizado.")
            continue
        write_character(base, spec)
        # Arcano trae música .ogg; Filo e Ingeniero solo efectos (la música es opcional)
        gen_assets.add_assets(base, cid, spec["character"]["color"], music_fmt="ogg" if cid == "arcano" else None)
    # Cronos y Titán conservan sus ataques, fases y scripts originales.
    # Aquí solo se crean retratos, sprites, skins y sonidos propios.
    for cid, color, name in (("cronos", "#c9a0ff", "Cronos"), ("titan", "#7fb2ff", "Titán")):
        base = os.path.join(ROOT, "characters", cid)
        make_portrait(os.path.join(base, "assets", "portraits", "profile.png"), name, color)
        gen_assets.add_assets(base, cid, color)
    for cid, spec in SAMPLE.items():
        src = os.path.join(ROOT, "samples", cid)
        write_character(src, spec)
        # El mod de ejemplo mezcla formatos (wav + ogg + mp3) para probar todos los decodificadores
        gen_assets.add_assets(src, cid, spec["character"]["color"], music_fmt="mp3", wav_events=("jump", "hit"))
        zip_dir(src, os.path.join(ROOT, "samples", cid + ".cha"))
    print("Listo")
