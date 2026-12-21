#!/usr/bin/env python3
"""Genera assets de ejemplo (skins, hojas de sprites, sonidos y música) para los personajes.

Se llama desde gen_characters.py; también puede usarse como referencia del formato:
cada personaje puede traer SPRITES por estado, SKINS, SONIDOS y MÚSICA (todo opcional).
Requiere Pillow, numpy y ffmpeg (solo para convertir a .ogg/.mp3).

Convenciones de las hojas de sprites (ver README):
  * Una imagen PNG con los cuadros en horizontal, todos del mismo tamaño.
  * El personaje mira a la DERECHA; el punto de anclaje es el centro de los pies (centro-abajo).
  * 1 px del sprite = 1 px del juego (multiplicado por "scale" de la skin).
  * Se dibujan en grises y la skin los tiñe con "tint": una hoja sirve para varias skins.
"""
import json
import math
import os
import subprocess
import wave

import numpy as np
from PIL import Image, ImageChops, ImageDraw

SR = 22050
S = 3                      # supersampling para suavizar el dibujo
FW, FH = 128, 168          # tamaño de cuadro de los sprites del luchador
PIVOT = (64, 164)          # pies


# ================================================================ sonido

def _env(n, attack=0.005, release=0.5):
    t = np.linspace(0, 1, n)
    e = np.minimum(1.0, t / max(attack, 1e-4)) * np.exp(-t / max(release, 1e-4) * 3.0)
    return e


def sweep(f0, f1, dur, wave_kind="sine", vol=0.5, release=0.6):
    n = int(SR * dur)
    f = np.linspace(f0, f1, n)
    ph = np.cumsum(2 * np.pi * f / SR)
    if wave_kind == "square":
        w = np.sign(np.sin(ph)) * 0.6
    elif wave_kind == "saw":
        w = (2 * ((ph / (2 * np.pi)) % 1.0) - 1.0) * 0.7
    else:
        w = np.sin(ph)
    return w * _env(n, release=release) * vol


def noise(dur, vol=0.5, lp=0.3, release=0.35, seed=1):
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    x = rng.uniform(-1, 1, n)
    y = np.zeros(n)
    a = lp
    for i in range(1, n):
        y[i] = y[i - 1] + a * (x[i] - y[i - 1])
    return y / max(1e-6, np.abs(y).max()) * _env(n, release=release) * vol


def ping(freqs, dur, vol=0.4):
    n = int(SR * dur)
    t = np.arange(n) / SR
    out = sum(np.sin(2 * np.pi * f * t) for f in freqs) / len(freqs)
    return out * _env(n, release=0.4) * vol


def seq(notes, step, wave_kind="square", vol=0.35):
    return np.concatenate([sweep(f, f, step, wave_kind, vol, release=0.8) for f in notes])


def pad(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return np.clip(out, -1, 1)


def write_wav(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    pcm = (np.clip(data, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def convert(wav_path, fmt):
    """Convierte un .wav a .ogg o .mp3 con ffmpeg y borra el .wav."""
    out = wav_path[:-4] + "." + fmt
    codec = ["-c:a", "libvorbis", "-q:a", "2"] if fmt == "ogg" else ["-c:a", "libmp3lame", "-q:a", "5"]
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path] + codec + [out], check=True)
    os.remove(wav_path)
    return out


def make_sounds(base, k, fmt_of, attack_cols):
    """k = factor de tono del personaje. Devuelve el diccionario `sounds` de character.json."""
    S_ = {}
    a = os.path.join(base, "audio")
    sounds = {
        "jump": [sweep(300 * k, 640 * k, 0.18, "square", 0.3)],
        "hurt": [sweep(430 * k, 170 * k, 0.24, "saw", 0.4)],
        "hit": [pad(noise(0.13, 0.7, 0.5, 0.25, 3), sweep(160 * k, 55 * k, 0.13, "sine", 0.7)),
                pad(noise(0.11, 0.7, 0.6, 0.25, 4), sweep(210 * k, 70 * k, 0.11, "sine", 0.7))],
        "block": [ping([820, 1210, 1730], 0.2, 0.5)],
        "parry": [ping([1500, 2250, 3010], 0.35, 0.5)],
        "guard_break": [pad(noise(0.3, 0.6, 0.4, 0.5, 5), sweep(420 * k, 70 * k, 0.32, "saw", 0.5))],
        "ko": [sweep(520 * k, 60 * k, 0.8, "saw", 0.5, release=0.9)],
        "intro": [seq([392 * k, 494 * k, 587 * k], 0.14)],
        "win": [seq([392 * k, 494 * k, 587 * k, 784 * k], 0.16)],
        "escudo": [sweep(200 * k, 520 * k, 0.16, "sine", 0.45)],
        "ataque_1": [pad(noise(0.12, 0.5, 0.25, 0.4, 6), sweep(500 * k, 900 * k, 0.1, "sine", 0.2))],
        "ataque_2": [pad(noise(0.2, 0.6, 0.2, 0.5, 7), sweep(300 * k, 150 * k, 0.2, "saw", 0.25))],
        "ataque_3": [pad(noise(0.25, 0.6, 0.15, 0.5, 8), sweep(250 * k, 700 * k, 0.25, "saw", 0.25))],
        "ulti": [pad(noise(0.7, 0.55, 0.12, 0.7, 9), sweep(120 * k, 900 * k, 0.7, "saw", 0.35, release=0.9))],
    }
    for slot, data in attack_cols.items():
        sounds[slot + "_hit"] = data(k)
    out = {}
    for ev, variants in sounds.items():
        names = []
        for i, data in enumerate(variants):
            name = "audio/%s%s" % (ev, "" if i == 0 else str(i + 1))
            wav_path = os.path.join(base, name + ".wav")
            write_wav(wav_path, data)
            fmt = fmt_of(ev)
            if fmt != "wav":
                convert(wav_path, fmt)
            names.append(name + "." + fmt)
        out[ev] = names if len(names) > 1 else names[0]
    return out


def make_music(base, fmt, root=220.0):
    """Bucle de 8 s: bajo + arpegio."""
    minor = [0, 3, 7, 12, 7, 3]
    beat = 0.5
    parts = []
    for bar in range(4):
        r = root * (1.0 if bar % 2 == 0 else 0.75)
        notes = [r * 2 ** (m / 12) for m in minor] * 2
        arp = seq(notes[:4], beat / 2, "square", 0.12)
        arp = np.concatenate([arp] + [seq([n], beat / 2, "square", 0.12) for n in notes[4:8]])
        bass = np.concatenate([sweep(r / 2, r / 2, beat, "saw", 0.22, 0.7) for _ in range(4)])
        n = int(SR * beat * 4)
        parts.append(pad(arp[:n], bass[:n]))
    data = np.concatenate(parts)
    wav_path = os.path.join(base, "audio", "musica.wav")
    write_wav(wav_path, data * 0.8)
    convert(wav_path, fmt)
    return "audio/musica." + fmt


# ================================================================ sprites

LIGHT, MID, DARK, LINE = (236, 236, 236, 255), (190, 190, 190, 255), (120, 120, 120, 255), (45, 45, 45, 255)


def P(*pts):
    return [(x * S, y * S) for x, y in pts]


def line(d, a, b, w, col=MID):
    d.line(P(a, b), fill=col, width=int(w * S))
    for p in (a, b):
        r = w * 0.5
        d.ellipse([(p[0] - r) * S, (p[1] - r) * S, (p[0] + r) * S, (p[1] + r) * S], fill=col)


def circle(d, c, r, fill, outline=LINE):
    d.ellipse([(c[0] - r) * S, (c[1] - r) * S, (c[0] + r) * S, (c[1] + r) * S], fill=fill, outline=outline, width=S)


def draw_figure(char, w, h, pose, pivot=PIVOT):
    """Dibuja un luchador de pie en un lienzo (w x h). `pose` ajusta la animación."""
    img = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    px, py = pivot
    crouch = pose.get("crouch", 0)
    bob = pose.get("bob", 0)
    lean = pose.get("lean", 0)
    hip = (px + lean * 0.3, py - 44 + crouch + bob)
    sho = (px + lean, py - 92 + crouch * 1.4 + bob)
    head = (px + lean * 1.2 + 3, py - 108 + crouch * 1.5 + bob)
    # piernas
    fl, fr = pose.get("feet", (-12, 12))
    lift = pose.get("lift", (0, 0))
    line(d, hip, (px + fl, py - lift[0]), 11, DARK)
    line(d, hip, (px + fr, py - lift[1]), 11, DARK)
    # cuerpo
    robe = char in ("arcano", "cronos")
    if char == "titan":
        # Armadura pesada y hombros anchos.
        d.polygon(P((px - 30, sho[1] + 8), (px + 30, sho[1] + 8), (px + 25, hip[1] + 8), (px - 25, hip[1] + 8)), fill=LIGHT, outline=LINE)
        d.polygon(P((px - 38, sho[1] + 5), (px - 20, sho[1] - 8), (px - 5, sho[1] + 12), (px - 30, sho[1] + 24)), fill=MID, outline=LINE)
        d.polygon(P((px + 38, sho[1] + 5), (px + 20, sho[1] - 8), (px + 5, sho[1] + 12), (px + 30, sho[1] + 24)), fill=MID, outline=LINE)
    elif robe:
        d.polygon(P((hip[0] - 22, py - 4), (hip[0] + 22, py - 4), (sho[0] + 12, sho[1]), (sho[0] - 12, sho[1])), fill=MID, outline=LINE)
    else:
        d.rounded_rectangle([(hip[0] - 15) * S, sho[1] * S, (hip[0] + 15) * S, (hip[1] + 4) * S], radius=8 * S, fill=LIGHT, outline=LINE, width=S)
    # mochila (ingeniero)
    if char == "ingeniero":
        d.rounded_rectangle([(hip[0] - 28) * S, (sho[1] + 4) * S, (hip[0] - 12) * S, (hip[1] - 8) * S], radius=4 * S, fill=DARK, outline=LINE, width=S)
    # cabeza
    circle(d, head, 15, LIGHT)
    d.rectangle([(head[0] + 3) * S, (head[1] - 2) * S, (head[0] + 15) * S, (head[1] + 2) * S], fill=LINE)
    # accesorio
    if char == "arcano":
        d.polygon(P((head[0] - 20, head[1] - 8), (head[0] + 18, head[1] - 8), (head[0] - 2, head[1] - 46)), fill=MID, outline=LINE)
    elif char == "filo":
        d.rectangle([(head[0] - 16) * S, (head[1] - 8) * S, (head[0] + 16) * S, (head[1] - 3) * S], fill=DARK)
        line(d, (head[0] - 14, head[1] - 5), (head[0] - 34, head[1] + 4 + pose.get("bob", 0) * 0.5), 5, MID)
    elif char == "cronos":
        # Capucha y reloj en el pecho.
        d.pieslice([(head[0] - 19) * S, (head[1] - 23) * S, (head[0] + 19) * S, (head[1] + 17) * S], 180, 360, fill=DARK, outline=LINE, width=S)
        d.ellipse([(px - 13) * S, (py - 78) * S, (px + 13) * S, (py - 52) * S], outline=LIGHT, width=3 * S)
        d.line(P((px, py - 76), (px + 7, py - 66)), fill=LIGHT, width=2 * S)
    elif char == "titan":
        # Yelmo con cuernos y visor.
        d.polygon(P((head[0] - 16, head[1] - 7), (head[0] - 28, head[1] - 28), (head[0] - 5, head[1] - 17)), fill=LIGHT, outline=LINE)
        d.polygon(P((head[0] + 16, head[1] - 7), (head[0] + 28, head[1] - 28), (head[0] + 5, head[1] - 17)), fill=LIGHT, outline=LINE)
        d.rectangle([(head[0] - 13) * S, (head[1] - 3) * S, (head[0] + 14) * S, (head[1] + 3) * S], fill=LINE)
    elif char == "ingeniero":
        d.pieslice([(head[0] - 17) * S, (head[1] - 20) * S, (head[0] + 17) * S, (head[1] + 14) * S], 180, 360, fill=DARK, outline=LINE, width=S)
    else:   # sombra: capucha
        d.pieslice([(head[0] - 19) * S, (head[1] - 21) * S, (head[0] + 17) * S, (head[1] + 15) * S], 150, 390, fill=DARK, outline=LINE, width=S)
    # brazo + arma
    ang = pose.get("arm", 0.5)      # radianes; 0 = hacia delante, positivo = hacia abajo
    ln = pose.get("arm_len", 24)
    hand = (sho[0] + math.cos(ang) * ln, sho[1] + 4 + math.sin(ang) * ln)
    line(d, (sho[0], sho[1] + 4), hand, 9, MID)
    wl = pose.get("weapon_len", 1.0)
    wa = pose.get("weapon_ang", ang - 0.9)
    if char == "arcano":
        tip = (hand[0] + math.cos(wa) * 34 * wl, hand[1] + math.sin(wa) * 34 * wl)
        line(d, (hand[0] - math.cos(wa) * 18, hand[1] - math.sin(wa) * 18), tip, 5, DARK)
        circle(d, tip, 7, LIGHT)
    elif char == "filo":
        tip = (hand[0] + math.cos(wa) * 64 * wl, hand[1] + math.sin(wa) * 64 * wl)
        line(d, hand, tip, 6, LIGHT)
        line(d, (hand[0] - math.sin(wa) * 8, hand[1] + math.cos(wa) * 8), (hand[0] + math.sin(wa) * 8, hand[1] - math.cos(wa) * 8), 5, DARK)
    elif char == "ingeniero":
        d.rounded_rectangle([hand[0] * S, (hand[1] - 7) * S, (hand[0] + 28 * wl) * S, (hand[1] + 7) * S], radius=3 * S, fill=DARK, outline=LINE, width=S)
    elif char == "cronos":
        tip = (hand[0] + math.cos(wa) * 48 * wl, hand[1] + math.sin(wa) * 48 * wl)
        line(d, hand, tip, 5, LIGHT)
        circle(d, tip, 11, MID, LIGHT)
    elif char == "titan":
        tip = (hand[0] + math.cos(wa) * 44 * wl, hand[1] + math.sin(wa) * 44 * wl)
        line(d, hand, tip, 12, DARK)
        line(d, (hand[0], hand[1] - 8), (hand[0], hand[1] + 8), 5, LIGHT)
    else:
        tip = (hand[0] + math.cos(wa) * 26 * wl, hand[1] + math.sin(wa) * 26 * wl)
        line(d, hand, tip, 4, LIGHT)
    # escudo
    if pose.get("guard"):
        circle(d, (px + 26, py - 62), 30, (255, 255, 255, 70), (255, 255, 255, 220))
    if pose.get("slash"):
        r = pose["slash"]
        d.arc([(px + 10) * S, (py - 130) * S, (px + 10 + r * 2) * S, (py - 130 + r * 2 + 40) * S], 280, 80, fill=(255, 255, 255, 230), width=7 * S)
    return img.resize((w, h), Image.LANCZOS)


def sheet(frames):
    w, h = frames[0].size
    out = Image.new("RGBA", (w * len(frames), h), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        out.paste(f, (i * w, 0))
    return out


def make_sprites(base, char):
    """Escribe las hojas de estados y de ataques. Devuelve (sprites, attacks) para la skin."""
    def fig(pose):
        return draw_figure(char, FW, FH, pose)

    d = os.path.join(base, "assets", "skins", "base")
    os.makedirs(d, exist_ok=True)
    sheets = {
        "idle": ([fig({"bob": b, "arm": 0.55 + b * 0.02}) for b in (0, -1.5, -2.5, -1.5)], 6, True),
        "walk": ([fig({"bob": -abs(math.sin(i / 6 * math.pi)) * 3, "feet": (-12 + 18 * math.sin(i / 6 * 2 * math.pi), 12 - 18 * math.sin(i / 6 * 2 * math.pi)),
                       "lift": (max(0, 8 * math.sin(i / 6 * 2 * math.pi)), max(0, -8 * math.sin(i / 6 * 2 * math.pi))), "lean": 4}) for i in range(6)], 12, True),
        "air": ([fig({"feet": (-8, 16), "lift": (14, 4), "arm": -0.5, "lean": 3}), fig({"feet": (-12, 10), "lift": (6, 10), "arm": 0.9})], 4, True),
        "hit": ([fig({"lean": -10, "arm": 1.3, "bob": 2}), fig({"lean": -14, "arm": 1.5, "bob": 4, "crouch": 4})], 8, False),
        "guard": ([fig({"guard": True, "arm": -0.2, "lean": 2, "crouch": 3}), fig({"guard": True, "arm": -0.3, "lean": 2, "crouch": 4})], 6, True),
    }
    sprites = {}
    for st, (frames, fps, loop) in sheets.items():
        sheet(frames).save(os.path.join(d, st + ".png"))
        sprites[st] = {"file": "assets/skins/base/%s.png" % st, "frames": len(frames), "fps": fps}
    # KO: lienzo ancho para que el cuerpo caiga hacia atrás (izquierda)
    kw = 256
    ko_frames = []
    for ang in (35, 65, 90):
        kp = (kw // 2, 150)     # pivote algo elevado: el cuerpo tumbado cabe en el cuadro
        base_img = draw_figure(char, kw, FH, {"lean": -8, "arm": 1.4}, pivot=kp)
        ko_frames.append(base_img.rotate(ang, center=kp, resample=Image.BICUBIC))
    sheet(ko_frames).save(os.path.join(d, "ko.png"))
    sprites["ko"] = {"file": "assets/skins/base/ko.png", "frames": 3, "fps": 7}
    # ataques: carga -> golpe -> recogida
    attacks = {}
    for i, slot in enumerate(["ataque_1", "ataque_2", "ataque_3", "ulti"]):
        n = 5
        frames = []
        for f in range(n):
            t = f / (n - 1)
            if t < 0.4:
                pose = {"arm": -2.2 + t * 3.0, "lean": -6 * (1 - t), "crouch": 4 * (0.4 - t), "arm_len": 20, "weapon_ang": -2.4}
            else:
                u = (t - 0.4) / 0.6
                pose = {"arm": -0.1 - 0.1 * i * u, "lean": 8 + 2 * i, "arm_len": 28 + 12 * (1 - abs(u - 0.4)), "weapon_ang": -0.1 + 0.4 * u,
                        "weapon_len": 1.0 + 0.15 * (1 - u)}
                if slot in ("ataque_2", "ataque_3") and 0.45 < t < 0.9:
                    pose["slash"] = 40 + 10 * i
                if slot == "ulti":
                    pose["feet"] = (-18, 18)
            frames.append(fig(pose))
        sheet(frames).save(os.path.join(d, slot + ".png"))
        attacks[slot] = {"file": "assets/skins/base/%s.png" % slot, "frames": n, "fps": 12}
    return sprites, attacks


def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def make_projectile(path, kind, color, w, h, frames=4):
    r, g, b = hex_rgb(color)
    out = Image.new("RGBA", (w * frames, h), (0, 0, 0, 0))
    for f in range(frames):
        im = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        pulse = 0.85 + 0.15 * math.sin(f / frames * 2 * math.pi)
        if kind == "orb":
            for rr, a in ((0.5, 70), (0.38, 140), (0.24, 255)):
                rad = min(w, h) * rr * pulse
                col = (r, g, b, a) if rr > 0.25 else (255, 255, 255, 255)
                d.ellipse([(w / 2 - rad) * S, (h / 2 - rad) * S, (w / 2 + rad) * S, (h / 2 + rad) * S], fill=col)
        else:   # rayo / cuchilla alargada
            d.rounded_rectangle([0, h * 0.2 * S, w * S, h * 0.8 * S], radius=h * 0.3 * S, fill=(r, g, b, 120))
            d.rounded_rectangle([w * 0.1 * S, h * 0.38 * S, w * S, h * 0.62 * S], radius=h * 0.2 * S, fill=(255, 255, 255, 235))
            off = (f - frames / 2) * 6
            d.polygon([(w * 0.5 * S, (h * 0.2 + off) * S), (w * 0.7 * S, h * 0.5 * S), (w * 0.5 * S, (h * 0.8 - off) * S)], fill=(r, g, b, 200))
        out.paste(im.resize((w, h), Image.LANCZOS), (f * w, 0))
    out.save(path)


def make_entity(path, kind, color, w, h, frames=4):
    r, g, b = hex_rgb(color)
    w, h = int(min(w, 220)), int(min(h, 200))
    out = Image.new("RGBA", (w * frames, h), (0, 0, 0, 0))
    for f in range(frames):
        im = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        pu = 0.5 + 0.5 * math.sin(f / frames * 2 * math.pi)
        if kind == "turret":
            d.rectangle([w * 0.2 * S, h * 0.55 * S, w * 0.8 * S, h * S], fill=(r // 2, g // 2, b // 2, 255), outline=LINE, width=S)
            d.ellipse([w * 0.15 * S, h * 0.2 * S, w * 0.85 * S, h * 0.7 * S], fill=(r, g, b, 255), outline=LINE, width=S)
            d.rectangle([w * 0.5 * S, (h * 0.37 - 4) * S, w * S, (h * 0.37 + 4) * S], fill=(255, 255, 255, 255))
        elif kind == "barrier":
            d.rounded_rectangle([0, 0, w * S - 1, h * S - 1], radius=6 * S, fill=(r, g, b, int(90 + 50 * pu)), outline=(r, g, b, 255), width=3 * S)
        elif kind == "trap":
            d.rectangle([0, (h - 10) * S, w * S, h * S], fill=(r, g, b, 255))
            d.ellipse([(w / 2 - 5 - 3 * pu) * S, (h - 18 - 3 * pu) * S, (w / 2 + 5 + 3 * pu) * S, (h - 6) * S], fill=(255, 255, 255, 230))
        elif kind == "zone":
            d.rounded_rectangle([0, 0, w * S - 1, h * S - 1], radius=8 * S, fill=(r, g, b, int(40 + 40 * pu)), outline=(r, g, b, 220), width=2 * S)
        else:   # summon
            d.rounded_rectangle([w * 0.15 * S, h * 0.25 * S, w * 0.85 * S, h * S], radius=8 * S, fill=(r, g, b, 255), outline=LINE, width=S)
            d.ellipse([w * 0.25 * S, 0, w * 0.75 * S, h * 0.4 * S], fill=(255, 255, 255, 240), outline=LINE, width=S)
        out.paste(im.resize((w, h), Image.LANCZOS), (f * w, 0))
    out.save(path)
    return w


def tint_portrait(src, dst, tint):
    img = Image.open(src).convert("RGB")
    t = Image.new("RGB", img.size, tint)
    ImageChops.multiply(img, t).save(dst)


def mix(color, t, other=(255, 255, 255)):
    c = hex_rgb(color)
    return "#%02x%02x%02x" % tuple(int(c[i] + (other[i] - c[i]) * t) for i in range(3))


ALT_SKINS = {
    "cronos": [("paradoja", "Paradoja", "#75e6d2")],
    "titan": [("obsidiana", "Obsidiana", "#8c9bb5")],
    "arcano": [("hielo", "Hielo", "#9fe8ff"), ("eclipse", "Eclipse", "#c79bff")],
    "filo": [("acero", "Acero", "#cfd6e6")],
    "ingeniero": [("oxido", "Óxido", "#d98c4a")],
    "sombra": [("carmesi", "Carmesí", "#ff6b6b")],
}
PITCH = {"arcano": 1.0, "filo": 0.85, "ingeniero": 0.7, "sombra": 1.25, "cronos": 0.92, "titan": 0.58}


def add_assets(base, cid, color, music_fmt=None, wav_events=()):
    """Genera los assets del personaje en `base` y los registra en character.json."""
    cj_path = os.path.join(base, "character.json")
    with open(cj_path, encoding="utf-8") as f:
        cj = json.load(f)

    sprites, attacks = make_sprites(base, cid)
    projectiles, entities = {}, {}
    for slot in ("ataque_1", "ataque_2", "ataque_3", "ulti"):
        with open(os.path.join(base, "attacks", slot + ".json"), encoding="utf-8") as f:
            a = json.load(f)
        d = os.path.join(base, "assets", "skins", "base")
        if a.get("kind") == "projectile":
            pj = a["projectile"]
            w, h = int(pj["w"] * 1.3), int(pj["h"] * 1.3)
            kind = "orb" if abs(pj["w"] - pj["h"]) < 8 else "beam"
            make_projectile(os.path.join(d, "proj_%s.png" % slot), kind, pj.get("color", a.get("color", "#ffffff")), w, h)
            projectiles[slot] = {"file": "assets/skins/base/proj_%s.png" % slot, "frames": 4, "fps": 12}
        elif a.get("kind") == "spawn":
            sp = a["spawn"]
            w = make_entity(os.path.join(d, "ent_%s.png" % slot), sp["entity"], sp.get("color", a.get("color", "#ffffff")), sp["w"], sp["h"])
            entities[slot] = {"file": "assets/skins/base/ent_%s.png" % slot, "frames": 4, "fps": 8}

    portrait = cj.get("portrait", "assets/portraits/profile.png")
    skins = [{
        "id": "default", "name": "Clásica", "tint": mix(color, 0.25), "color": color,
        "portrait": portrait, "scale": 1.0, "anchor": [0, 0],
        "sprites": sprites, "attacks": attacks, "projectiles": projectiles, "entities": entities,
    }]
    for sid, name, tint in ALT_SKINS.get(cid, []):
        pdir = os.path.join(base, "assets", "skins", sid)
        os.makedirs(pdir, exist_ok=True)
        tint_portrait(os.path.join(base, portrait), os.path.join(pdir, "portrait.png"), hex_rgb(tint))
        # "base": reutiliza las hojas de la skin clásica; solo cambia tinte, color y retrato
        skins.append({"id": sid, "name": name, "base": "default", "tint": tint, "color": mix(tint, 0.0),
                      "portrait": "assets/skins/%s/portrait.png" % sid})
    cj["skins"] = skins

    def fmt_of(ev):
        return "wav" if ev in wav_events else "ogg"

    hit_extra = {}
    if cid == "arcano":
        hit_extra = {"ataque_2": lambda k: [pad(noise(0.25, 0.7, 0.7, 0.4, 11), sweep(600 * k, 200 * k, 0.2, "saw", 0.3))]}
    cj["sounds"] = make_sounds(base, PITCH[cid], fmt_of, hit_extra)
    if music_fmt:
        cj["music"] = make_music(base, music_fmt, 220.0 * PITCH[cid])
    with open(cj_path, "w", encoding="utf-8") as f:
        json.dump(cj, f, ensure_ascii=False, indent=2)
        f.write("\n")
