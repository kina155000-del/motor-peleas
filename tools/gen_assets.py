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
from PIL import Image, ImageChops, ImageDraw, ImageFilter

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
    """Sprite estilizado con silueta, capas de vestuario y detalles propios por personaje."""
    img = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    px, py = pivot
    crouch, bob, lean = pose.get("crouch", 0), pose.get("bob", 0), pose.get("lean", 0)
    hip = (px + lean * 0.3, py - 44 + crouch + bob)
    sho = (px + lean, py - 92 + crouch * 1.4 + bob)
    head = (px + lean * 1.2 + 3, py - 108 + crouch * 1.5 + bob)
    guard = pose.get("guard", False)
    fl, fr = pose.get("feet", (-12, 12))
    lift = pose.get("lift", (0, 0))

    # Paleta neutra con varios valores: la skin aplica el color principal al final.
    ink = (34, 36, 49, 255)
    shadow = (83, 88, 105, 255)
    mid = (158, 166, 181, 255)
    light = (226, 231, 239, 255)
    shine = (255, 255, 255, 255)
    accent = (194, 199, 211, 255)

    def poly(points, fill, outline=ink, width=1):
        d.polygon(P(*points), fill=fill, outline=outline)
        if width > 1:
            d.line(P(*(points + [points[0]])), fill=outline, width=width * S, joint="curve")

    def panel(box, fill, outline=ink, radius=4):
        d.rounded_rectangle(tuple(v * S for v in box), radius=radius * S,
                            fill=fill, outline=outline, width=S)

    def limb(a, b, width=9, col=mid):
        line(d, a, b, width + 3, ink)
        line(d, a, b, width, col)

    if char == "cronos":
        ph = pose.get("t", 0.0) * math.tau
        hc = (sho[0] - 3, sho[1] - 6)
        d.ellipse(((hc[0] - 34) * S, (hc[1] - 34) * S, (hc[0] + 34) * S, (hc[1] + 34) * S), fill=(120, 124, 150, 90), outline=light, width=2 * S)
        d.ellipse(((hc[0] - 28) * S, (hc[1] - 28) * S, (hc[0] + 28) * S, (hc[1] + 28) * S), outline=accent, width=S)
        for k in range(12):
            a = k / 12 * math.tau - math.pi / 2
            r0 = 24 if k % 3 == 0 else 27
            d.line(P((hc[0] + math.cos(a) * r0, hc[1] + math.sin(a) * r0), (hc[0] + math.cos(a) * 31, hc[1] + math.sin(a) * 31)), fill=shine, width=(2 if k % 3 == 0 else 1) * S)
        d.line(P(hc, (hc[0] + math.cos(ph) * 24, hc[1] + math.sin(ph) * 24)), fill=shine, width=2 * S)
        d.line(P(hc, (hc[0] + math.cos(ph * 0.083 - 1) * 15, hc[1] + math.sin(ph * 0.083 - 1) * 15)), fill=light, width=3 * S)
        d.ellipse(((hc[0] - 3) * S, (hc[1] - 3) * S, (hc[0] + 3) * S, (hc[1] + 3) * S), fill=shine, outline=ink, width=S)

    if char == "claudius":
        ph = pose.get("t", 0.0) * math.tau
        fly = -lean * 0.8
        # paludamentum: capa corta que ondea detrás del hombro
        cb = (sho[0] - 7, sho[1] + 4)
        cape = []
        for k in range(7):
            u = k / 6
            cape.append((cb[0] - u * (30 + fly) + math.sin(ph + u * 3) * 3.5 * u, cb[1] + u * 58 + math.sin(ph + u * 3) * 2 * u))
        poly([cb, (cb[0] + 9, cb[1] + 4)] + [(x + 6, y + 6) for x, y in cape[::-1]] + [(cape[0][0] - 4, cape[0][1])], shadow, ink, 2)
        d.line(P(cb, cape[-1]), fill=mid, width=2 * S)
        if pose.get("burst"):
            fx = Image.new("RGBA", img.size, (0, 0, 0, 0))
            fd = ImageDraw.Draw(fx)
            cx_, cy_ = sho[0] + 6, sho[1] + 14
            for k in range(14):
                a = k / 14 * math.tau + ph * 0.2
                r0, r1 = 24, 24 + pose["burst"] * (0.6 + 0.4 * (k % 2))
                fd.line(P((cx_ + math.cos(a) * r0, cy_ + math.sin(a) * r0), (cx_ + math.cos(a) * r1, cy_ + math.sin(a) * r1)), fill=(255, 255, 255, 220), width=(3 if k % 2 else 2) * S)
            for rr, al in ((pose["burst"] * 0.55, 150), (pose["burst"] * 0.8, 80)):
                fd.ellipse(((cx_ - rr) * S, (cy_ - rr) * S, (cx_ + rr) * S, (cy_ + rr) * S), outline=(255, 255, 255, al), width=3 * S)
            fx = fx.filter(ImageFilter.GaussianBlur(0.6 * S))
            img = Image.alpha_composite(img, fx)
            d = ImageDraw.Draw(img)

    # Botas y piernas, con rodilleras y pequeñas placas.
    for x, lift_y, knee_shift in ((px + fl, lift[0], -3), (px + fr, lift[1], 3)):
        knee = (px + (x - px) * 0.42, py - 25 - lift_y * 0.45)
        foot = (x, py - lift_y)
        limb(hip, knee, 10, shadow)
        limb(knee, foot, 9, mid)
        d.ellipse(((knee[0] - 5) * S, (knee[1] - 5) * S, (knee[0] + 5) * S, (knee[1] + 5) * S), fill=light, outline=ink, width=S)
        panel((foot[0] - 8, foot[1] - 4, foot[0] + 8, foot[1] + 2), shadow, ink, 3)
        d.line(P((knee[0] - 3, knee[1]), (knee[0] + 3, knee[1] - 2)), fill=shine, width=2 * S)

    # Torso con cortes de silueta diferentes, no una misma camiseta para todo el roster.
    if char in ("arcano", "cronos", "sombra"):
        poly([(hip[0]-21, py-5), (hip[0]+21, py-5), (sho[0]+14, sho[1]+2), (sho[0]-14, sho[1]+2)],
             shadow if char == "sombra" else mid)
        poly([(sho[0]-13, sho[1]+5), (sho[0]+13, sho[1]+5), (hip[0]+10, py-7), (hip[0]-10, py-7)], light)
        poly([(hip[0]-20, py-5), (hip[0], py-13), (hip[0]+20, py-5), (hip[0]+13, py+1), (hip[0]-13, py+1)], shadow)
        if char == "sombra":
            poly([(sho[0]-15, sho[1]+8), (sho[0]+15, sho[1]+8), (hip[0]+26, py-2), (hip[0]-26, py-2)], ink)
    elif char == "claudius":
        # coraza: lorica segmentata con bandas, y túnica corta con pteruges
        poly([(px-22, sho[1]+4), (px-17, sho[1]-3), (px+17, sho[1]-3), (px+22, sho[1]+4), (px+18, hip[1]+6), (px-18, hip[1]+6)], light)
        for k in range(5):
            yy = sho[1] + 6 + k * 8
            d.line(P((px-19+k*0.5, yy), (px+19-k*0.5, yy)), fill=shadow, width=2*S)
            d.line(P((px-19+k*0.5, yy+1), (px+19-k*0.5, yy+1)), fill=shine, width=S)
        d.line(P((px, sho[1]-3), (px, hip[1]+6)), fill=shadow, width=2*S)
        for k in range(7):
            x0 = hip[0] - 21 + k * 7
            poly([(x0, hip[1]+4), (x0+6, hip[1]+4), (x0+5+ (k-3)*0.8, py-13), (x0+1+(k-3)*0.8, py-13)], mid if k % 2 else shadow, ink, 1)
        panel((hip[0]-19, hip[1]-1, hip[0]+19, hip[1]+6), shadow, ink, 2)
        ell = d.ellipse(((hip[0]-4)*S, (hip[1]-1)*S, (hip[0]+4)*S, (hip[1]+6)*S), fill=light, outline=ink, width=S)
    elif char == "titan":
        poly([(px-28, sho[1]+5), (px-22, sho[1]-4), (px-8, sho[1]+1), (px+8, sho[1]+1),
              (px+22, sho[1]-4), (px+28, sho[1]+5), (px+23, hip[1]+10), (px-23, hip[1]+10)], light)
        poly([(px-30, sho[1]+8), (px-16, sho[1]-8), (px-3, sho[1]+10), (px-21, sho[1]+24)], mid)
        poly([(px+30, sho[1]+8), (px+16, sho[1]-8), (px+3, sho[1]+10), (px+21, sho[1]+24)], mid)
        panel((px-10, sho[1]+17, px+10, hip[1]+5), shadow, ink, 5)
    elif char == "ingeniero":
        panel((hip[0]-27, sho[1]+3, hip[0]-10, hip[1]-3), shadow, ink, 5)
        panel((hip[0]-24, sho[1]+9, hip[0]-13, hip[1]-10), mid, ink, 3)
        panel((sho[0]-15, sho[1]+3, sho[0]+15, hip[1]+4), light, ink, 5)
        d.line(P((sho[0]-10, sho[1]+17), (sho[0]+10, sho[1]+17)), fill=shadow, width=3*S)
    else:
        panel((hip[0]-15, sho[1]+1, hip[0]+15, hip[1]+4), light, ink, 7)
        poly([(hip[0]-15, hip[1]-8), (hip[0]+15, hip[1]-8), (hip[0]+11, py), (hip[0]-11, py)], mid)

    # Cuello, hombreras y emblema central.
    panel((sho[0]-7, sho[1]-5, sho[0]+7, sho[1]+10), shadow, ink, 3)
    if char in ("filo", "titan"):
        poly([(sho[0]-19, sho[1]+5), (sho[0]-9, sho[1]-5), (sho[0], sho[1]+5), (sho[0]-9, sho[1]+17)], light)
        poly([(sho[0]+19, sho[1]+5), (sho[0]+9, sho[1]-5), (sho[0], sho[1]+5), (sho[0]+9, sho[1]+17)], mid)
    if char == "claudius":
        poly([(sho[0]-20, sho[1]+6), (sho[0]-12, sho[1]-6), (sho[0]-2, sho[1]+4), (sho[0]-12, sho[1]+14)], mid)       # hombrera trasera
        poly([(sho[0]+22, sho[1]+6), (sho[0]+13, sho[1]-7), (sho[0]+1, sho[1]+4), (sho[0]+12, sho[1]+15)], light)      # hombrera delantera
        d.line(P((sho[0]+4, sho[1]-3), (sho[0]+16, sho[1]+9)), fill=shadow, width=2*S)
        # estrella de ocho puntas en el pecho
        sx, sy = sho[0]+1, sho[1]+19
        star = []
        for k in range(16):
            a = k / 16 * math.tau - math.pi / 2
            r = 9 if k % 2 == 0 else 3.6
            star.append((sx + math.cos(a) * r, sy + math.sin(a) * r))
        poly(star, shine, ink, 1)
    if char == "arcano":
        d.ellipse(((px-8)*S, (py-78)*S, (px+8)*S, (py-62)*S), fill=light, outline=ink, width=2*S)
        d.ellipse(((px-3)*S, (py-73)*S, (px+3)*S, (py-67)*S), fill=shine)
    elif char == "cronos":
        d.ellipse(((px-12)*S, (py-80)*S, (px+12)*S, (py-56)*S), fill=shadow, outline=light, width=2*S)
        d.ellipse(((px-8)*S, (py-76)*S, (px+8)*S, (py-60)*S), outline=shine, width=2*S)
        d.line(P((px, py-72), (px+5, py-66)), fill=shine, width=2*S)
    elif char == "ingeniero":
        panel((px-8, py-79, px+8, py-61), shadow, ink, 3)
        d.line(P((px-5, py-74), (px+5, py-74)), fill=shine, width=2*S)
    elif char == "filo":
        poly([(px-12, py-76), (px+14, py-83), (px+8, py-67), (px-10, py-65)], shadow)
    elif char == "titan":
        panel((px-13, py-82, px+13, py-57), shadow, ink, 4)
        d.line(P((px-10, py-70), (px+10, py-70)), fill=shine, width=3*S)
    else:
        d.ellipse(((px-7)*S, (py-78)*S, (px+7)*S, (py-64)*S), fill=shadow, outline=light, width=S)

    # Cabeza y rostro con visor/ojos legibles incluso en escala de combate.
    circle(d, head, 15, light)
    if char == "arcano":
        poly([(head[0]-19, head[1]-7), (head[0]+18, head[1]-7), (head[0]-2, head[1]-43)], shadow)
        poly([(head[0]-14, head[1]-10), (head[0]+12, head[1]-10), (head[0]-2, head[1]-35)], mid)
        d.line(P((head[0]-9, head[1]+1), (head[0]+10, head[1]+1)), fill=ink, width=3*S)
    elif char == "cronos":
        d.pieslice([(head[0]-19)*S, (head[1]-24)*S, (head[0]+19)*S, (head[1]+16)*S], 180, 360, fill=ink, outline=light, width=S)
        panel((head[0]-12, head[1]-3, head[0]+13, head[1]+6), shadow, ink, 3)
        d.ellipse(((head[0]-4)*S, (head[1]-1)*S, (head[0]+4)*S, (head[1]+3)*S), fill=shine)
    elif char == "filo":
        poly([(head[0]-17, head[1]-10), (head[0]+17, head[1]-10), (head[0]+13, head[1]+1), (head[0]-13, head[1]+1)], shadow)
        d.line(P((head[0]-10, head[1]-5), (head[0]+10, head[1]-5)), fill=shine, width=2*S)
    elif char == "titan":
        poly([(head[0]-14, head[1]-5), (head[0]-27, head[1]-29), (head[0]-5, head[1]-17),
              (head[0]+5, head[1]-17), (head[0]+27, head[1]-29), (head[0]+14, head[1]-5)], mid)
        panel((head[0]-13, head[1]-3, head[0]+13, head[1]+5), ink, light, 2)
        d.line(P((head[0]-9, head[1]+1), (head[0]+9, head[1]+1)), fill=shine, width=2*S)
    elif char == "claudius":
        ph = pose.get("t", 0.0) * math.tau
        wv = math.sin(ph) * 2.5
        # cresta transversal (penacho) que ondea hacia atrás
        crest = [(head[0]+10, head[1]-14), (head[0]+4, head[1]-30), (head[0]-8+wv*0.3, head[1]-36+wv*0.4), (head[0]-22+wv, head[1]-30+wv*0.6),
                 (head[0]-28+wv*1.4, head[1]-16), (head[0]-16+wv*0.6, head[1]-22+wv*0.3), (head[0]-4, head[1]-24), (head[0]+3, head[1]-17)]
        poly(crest, light, ink, 2)
        for k in range(5):
            f = k / 5
            d.line(P((head[0]+6-f*30+wv*f, head[1]-18-math.sin(f*3.1)*14), (head[0]+2-f*28+wv*f*1.2, head[1]-14-math.sin(f*3.1)*5)), fill=shadow, width=S)
        d.pieslice([(head[0]-18)*S, (head[1]-22)*S, (head[0]+18)*S, (head[1]+12)*S], 180, 360, fill=mid, outline=ink, width=2*S)
        panel((head[0]-18, head[1]-8, head[0]+18, head[1]-5), shadow, ink, 1)                 # ala de la galea
        poly([(head[0]-16, head[1]-4), (head[0]-11, head[1]+13), (head[0]-5, head[1]+10), (head[0]-8, head[1]-4)], mid, ink, 2)   # carrilleras
        poly([(head[0]+16, head[1]-4), (head[0]+11, head[1]+13), (head[0]+5, head[1]+10), (head[0]+8, head[1]-4)], mid, ink, 2)
        d.line(P((head[0]-9, head[1]-1), (head[0]-3, head[1]-3)), fill=ink, width=2*S)         # cejas serenas
        d.line(P((head[0]+3, head[1]-3), (head[0]+10, head[1]-1)), fill=ink, width=2*S)
        d.ellipse(((head[0]-8)*S, (head[1]+1)*S, (head[0]-4)*S, (head[1]+5)*S), fill=ink)
        d.ellipse(((head[0]+4)*S, (head[1]+1)*S, (head[0]+8)*S, (head[1]+5)*S), fill=ink)
        d.arc(P((head[0]-5, head[1]+4), (head[0]+5, head[1]+11)), 20, 160, fill=ink, width=2*S)  # media sonrisa
    elif char == "ingeniero":
        d.pieslice([(head[0]-17)*S, (head[1]-21)*S, (head[0]+17)*S, (head[1]+14)*S], 180, 360, fill=shadow, outline=ink, width=S)
        panel((head[0]-12, head[1]-4, head[0]+12, head[1]+4), ink, light, 3)
        d.ellipse(((head[0]-8)*S, (head[1]-2)*S, (head[0]-3)*S, (head[1]+2)*S), fill=shine)
        d.ellipse(((head[0]+3)*S, (head[1]-2)*S, (head[0]+8)*S, (head[1]+2)*S), fill=shine)
    else:
        d.pieslice([(head[0]-19)*S, (head[1]-22)*S, (head[0]+18)*S, (head[1]+15)*S], 150, 390, fill=ink, outline=light, width=S)
        panel((head[0]-12, head[1]-1, head[0]+12, head[1]+7), shadow, light, 3)
        d.line(P((head[0]-8, head[1]+2), (head[0]+8, head[1]+2)), fill=shine, width=2*S)

    # Brazos articulados. En guardia las manos cubren cara y torso: nunca se dibuja una esfera.
    right_wrist = (px + 40, sho[1] + 22)
    arm_ang = pose.get("arm", 0.5)
    arm_len = pose.get("arm_len", 24)
    if guard:
        arm_specs = [(-1, 2.35, 1.65), (1, 2.05, 1.9)]
    else:
        arm_specs = [(-1, 0.95, 1.0), (1, arm_ang, 0.45)]
    for side, shoulder_angle, elbow_angle in arm_specs:
        shoulder = (sho[0] + side * 12, sho[1] + 8)
        elbow = (shoulder[0] + math.cos(shoulder_angle) * arm_len, shoulder[1] + math.sin(shoulder_angle) * arm_len)
        wrist = (elbow[0] + math.cos(shoulder_angle + elbow_angle) * 17,
                 elbow[1] + math.sin(shoulder_angle + elbow_angle) * 17)
        if side == 1:
            right_wrist = (min(wrist[0] + 12, 108), wrist[1])
        limb(shoulder, elbow, 9, mid)
        limb(elbow, wrist, 7, light)
        d.ellipse(((wrist[0]-4)*S, (wrist[1]-4)*S, (wrist[0]+4)*S, (wrist[1]+4)*S), fill=shine, outline=ink, width=S)
        if char == "claudius" and side == -1:
            # scutum: escudo rectangular curvo con borde, umbo y la estrella
            big = 1.25 if (guard or pose.get("counter")) else 1.0
            cx_, cy_ = wrist[0] + 10 * big, wrist[1] - (4 if guard else 0)
            hw, hh = 15 * big, 33 * big
            if pose.get("counter"):
                gl = Image.new("RGBA", img.size, (0, 0, 0, 0))
                gd = ImageDraw.Draw(gl)
                for k in range(3):
                    rr = 1.0 + k * 0.18
                    gd.rounded_rectangle(((cx_ - hw * rr) * S, (cy_ - hh * rr) * S, (cx_ + hw * rr) * S, (cy_ + hh * rr) * S), radius=12 * S,
                                         outline=(255, 255, 255, 200 - k * 60), width=int((4 - k) * S))
                gl = gl.filter(ImageFilter.GaussianBlur(1.0 * S))
                img = Image.alpha_composite(img, gl)
                d = ImageDraw.Draw(img)
            panel((cx_ - hw, cy_ - hh, cx_ + hw, cy_ + hh), mid, ink, 9)
            panel((cx_ - hw + 3, cy_ - hh + 3, cx_ + hw - 3, cy_ + hh - 3), light, shadow, 7)
            d.line(P((cx_, cy_ - hh + 3), (cx_, cy_ + hh - 3)), fill=accent, width=2 * S)
            d.ellipse(((cx_ - 6) * S, (cy_ - 6) * S, (cx_ + 6) * S, (cy_ + 6) * S), fill=shadow, outline=ink, width=S)
            st = []
            for k in range(16):
                a = k / 16 * math.tau - math.pi / 2
                r = (9 if k % 2 == 0 else 3.4) * big
                st.append((cx_ + math.cos(a) * r, cy_ + math.sin(a) * r))
            poly(st, shine, ink, 1)
        if char == "claudius" and side == 1 and pose.get("pilum"):
            ang = pose.get("pilum_ang", -0.2)
            tip = (wrist[0] + math.cos(ang) * 64, wrist[1] + math.sin(ang) * 64)
            tail = (wrist[0] - math.cos(ang) * 14, wrist[1] - math.sin(ang) * 14)
            limb(tail, tip, 4, light)
            poly([(tip[0] + math.cos(ang) * 12, tip[1] + math.sin(ang) * 12), (tip[0] - math.sin(ang) * 4, tip[1] + math.cos(ang) * 4), (tip[0] + math.sin(ang) * 4, tip[1] - math.cos(ang) * 4)], shine, ink, 1)
        elif char == "claudius" and side == 1 and not guard:
            ang = pose.get("weapon_ang", -0.8)
            ln = 46 * pose.get("weapon_len", 1.0)
            tip = (wrist[0] + math.cos(ang) * ln, wrist[1] + math.sin(ang) * ln)
            nx, ny = -math.sin(ang), math.cos(ang)
            poly([(wrist[0] + math.cos(ang) * 8 + nx * 4, wrist[1] + math.sin(ang) * 8 + ny * 4),
                  (wrist[0] + math.cos(ang) * ln * 0.75 + nx * 5, wrist[1] + math.sin(ang) * ln * 0.75 + ny * 5),
                  tip,
                  (wrist[0] + math.cos(ang) * ln * 0.75 - nx * 5, wrist[1] + math.sin(ang) * ln * 0.75 - ny * 5),
                  (wrist[0] + math.cos(ang) * 8 - nx * 4, wrist[1] + math.sin(ang) * 8 - ny * 4)], shine, ink, 2)
            d.line(P((wrist[0] + math.cos(ang) * 12, wrist[1] + math.sin(ang) * 12), (tip[0] - math.cos(ang) * 6, tip[1] - math.sin(ang) * 6)), fill=mid, width=S)
            d.line(P((wrist[0] + nx * 9, wrist[1] + ny * 9), (wrist[0] - nx * 9, wrist[1] - ny * 9)), fill=shadow, width=4 * S)
            d.ellipse(((wrist[0] - 3) * S, (wrist[1] - 3) * S, (wrist[0] + 3) * S, (wrist[1] + 3) * S), fill=light, outline=ink, width=S)
        elif char == "filo" and side == 1 and not guard:
            ang = pose.get("weapon_ang", -0.8)
            ln = 58 * pose.get("weapon_len", 1.0)
            tip = (wrist[0] + math.cos(ang) * ln, wrist[1] + math.sin(ang) * ln)
            limb(wrist, tip, 6, shine)
            mid_pt = (wrist[0] + math.cos(ang) * ln * 0.5, wrist[1] + math.sin(ang) * ln * 0.5)
            d.line(P((wrist[0] + math.cos(ang) * 12, wrist[1] + math.sin(ang) * 12), (tip[0] - math.cos(ang) * 4, tip[1] - math.sin(ang) * 4)),
                   fill=mid, width=2 * S)
            nx, ny = -math.sin(ang), math.cos(ang)
            d.line(P((wrist[0] + nx * 8, wrist[1] + ny * 8), (wrist[0] - nx * 8, wrist[1] - ny * 8)), fill=shadow, width=4 * S)   # guarda
            d.ellipse(((wrist[0] - 3) * S, (wrist[1] - 3) * S, (wrist[0] + 3) * S, (wrist[1] + 3) * S), fill=ink)
            d.ellipse(((tip[0] - 2) * S, (tip[1] - 2) * S, (tip[0] + 2) * S, (tip[1] + 2) * S), fill=shine)
        elif char == "arcano" and side == 1 and not guard:
            tip = (wrist[0] + 25, wrist[1] - 28)
            limb(wrist, tip, 4, shadow)
            d.ellipse(((tip[0]-7)*S, (tip[1]-7)*S, (tip[0]+7)*S, (tip[1]+7)*S), fill=light, outline=ink, width=S)
        elif char == "ingeniero" and side == 1:
            panel((wrist[0]-2, wrist[1]-6, wrist[0]+23, wrist[1]+6), shadow, ink, 3)
            d.line(P((wrist[0]+3, wrist[1]), (wrist[0]+18, wrist[1])), fill=shine, width=2*S)
        elif char == "titan":
            panel((wrist[0]-8, wrist[1]-9, wrist[0]+9, wrist[1]+9), shadow, ink, 4)
            d.line(P((wrist[0]-5, wrist[1]-4), (wrist[0]+5, wrist[1]-4)), fill=light, width=2*S)
            d.line(P((wrist[0]-5, wrist[1]+1), (wrist[0]+5, wrist[1]+1)), fill=light, width=2*S)

    # Pañuelo, capa y faldones: acentos de movimiento para distinguir las siluetas.
    if char == "filo":
        ph = pose.get("t", 0.0) * math.tau
        w1, w2 = math.sin(ph) * 5, math.sin(ph + 1.4) * 6
        fly = -lean * 0.8          # al correr/golpear la tela se estira hacia atrás
        b = (sho[0] - 6, sho[1] + 7)
        # bufanda: cinta ondulante con ancho decreciente (la tela se estira hacia atrás al moverse)
        def ribbon(start, length, drop, w0, ph0, col):
            pts, n = [], 6
            for k in range(n + 1):
                u = k / n
                pts.append((start[0] - u * (length + fly) + math.sin(ph + ph0 + u * 3.0) * 3.5 * u,
                            start[1] + u * drop + math.sin(ph + ph0 + u * 3.0) * 5.0 * u))
            up, dn = [], []
            for k, (x, y) in enumerate(pts):
                wd = w0 * (1 - k / (n + 0.5))
                up.append((x, y - wd / 2)); dn.append((x, y + wd / 2))
            poly(up + dn[::-1], col, ink, 2)
        b = (sho[0] - 5, sho[1] + 8)
        ribbon(b, 36, 10, 8, 0.0, mid)
        ribbon((b[0] + 1, b[1] + 3), 28, 22, 7, 1.3, light)
        # cola de la cinta de la frente
        hb = (head[0] - 13, head[1] - 7)
        poly([hb, (hb[0] - 20 - fly * 0.6 + w2, hb[1] - 2 + w2 * 0.7), (hb[0] - 32 - fly * 0.6 + w2, hb[1] + 4 + w2),
              (hb[0] - 16 + w2 * 0.5, hb[1] + 5)], shine, ink, 2)
        # vaina de la segunda hoja cruzada en la cintura
        limb((hip[0] - 12, hip[1] - 4), (hip[0] - 40, hip[1] + 14), 5, shadow)
        d.ellipse(((hip[0] - 15) * S, (hip[1] - 7) * S, (hip[0] - 7) * S, (hip[1] + 1) * S), fill=light, outline=ink, width=S)
    elif char == "cronos":
        ph = pose.get("t", 0.0) * math.tau
        wv = math.sin(ph) * 4
        fly = -lean * 0.7
        # faldón central y dos colas de capa que ondean hacia atrás
        poly([(sho[0]-13, sho[1]+10), (sho[0]+13, sho[1]+10), (hip[0]+24, py-2), (hip[0]-24, py-2)], ink)
        poly([(sho[0]-10, sho[1]+8), (sho[0]-14, sho[1]+14), (hip[0]-34-fly+wv, py-12), (hip[0]-48-fly+wv*1.4, py-2), (hip[0]-26, py-2)], shadow, ink, 2)
        poly([(sho[0]-8, sho[1]+8), (sho[0]-12, sho[1]+16), (hip[0]-24-fly+wv*0.6, py-30), (hip[0]-40-fly+wv, py-20)], mid, ink, 2)
        d.line(P((hip[0]-48-fly+wv*1.4, py-2), (hip[0]-26, py-2)), fill=accent, width=2*S)
        # reloj de arena en la cintura
        hx, hy = hip[0] + 12, hip[1] + 1
        poly([(hx-5, hy-8), (hx+5, hy-8), (hx, hy), (hx+5, hy+8), (hx-5, hy+8), (hx, hy)], light, ink, 2)
        d.line(P((hx-2, hy-5), (hx+2, hy-5)), fill=shine, width=S)
    elif char == "titan":
        panel((px-24, py-27, px-11, py-4), shadow, ink, 3)
        panel((px+11, py-27, px+24, py-4), shadow, ink, 3)
        ph = pose.get("t", 0.0) * math.tau
        pulse = 1.0 + 0.5 * math.sin(ph)
        # taparrabos de placas colgando del cinturón
        poly([(hip[0]-16, hip[1]+2), (hip[0]+16, hip[1]+2), (hip[0]+11, py-34), (hip[0], py-28), (hip[0]-11, py-34)], mid, ink, 3)
        d.line(P((hip[0]-12, hip[1]+9), (hip[0]+12, hip[1]+9)), fill=shadow, width=2*S)
        # pinchos de las hombreras
        for sd in (-1, 1):
            bx = sho[0] + sd * 27
            poly([(bx - 6, sho[1] - 2), (bx + sd * 4, sho[1] - 20), (bx + 6, sho[1] - 2)], light, ink, 2)
            poly([(bx + sd * 8, sho[1] + 2), (bx + sd * 22, sho[1] - 6), (bx + sd * 10, sho[1] + 10)], mid, ink, 2)
        # núcleo de energía que late
        cx, cy = sho[0], sho[1] + 26
        d.ellipse(((cx - 9 * pulse) * S, (cy - 9 * pulse) * S, (cx + 9 * pulse) * S, (cy + 9 * pulse) * S), fill=(255, 255, 255, 70))
        d.ellipse(((cx - 6) * S, (cy - 6) * S, (cx + 6) * S, (cy + 6) * S), fill=shine, outline=ink, width=S)
        d.ellipse(((cx - 2.5) * S, (cy - 2.5) * S, (cx + 2.5) * S, (cy + 2.5) * S), fill=light)
        # cinta de remaches en el torso
        for k in (-1, 0, 1):
            d.ellipse(((px + k * 9 - 1.5) * S, (sho[1] + 14) * S, (px + k * 9 + 1.5) * S, (sho[1] + 17) * S), fill=shine)
    elif char == "ingeniero":
        ph = pose.get("t", 0.0) * math.tau
        d.line(P((px-18, py-35), (px+18, py-35)), fill=shadow, width=3*S)
        # antena de la mochila con baliza que parpadea
        ax = hip[0] - 24
        limb((ax, sho[1] + 6), (ax - 4, sho[1] - 20), 3, shadow)
        r = 4 if math.sin(ph) > 0 else 2.5
        d.ellipse(((ax - 4 - r) * S, (sho[1] - 20 - r) * S, (ax - 4 + r) * S, (sho[1] - 20 + r) * S), fill=shine, outline=ink, width=S)
        # manguera de la mochila al cinturón
        d.line(P((hip[0] - 22, sho[1] + 22), (hip[0] - 30, hip[1] - 2), (hip[0] - 14, hip[1] + 4)), fill=ink, width=5 * S, joint="curve")
        d.line(P((hip[0] - 22, sho[1] + 22), (hip[0] - 30, hip[1] - 2), (hip[0] - 14, hip[1] + 4)), fill=mid, width=3 * S, joint="curve")
        # bolsas del cinturón y llave inglesa enfundada
        panel((hip[0] + 6, hip[1] - 2, hip[0] + 17, hip[1] + 9), shadow, ink, 2)
        panel((hip[0] - 12, hip[1] - 2, hip[0] - 2, hip[1] + 9), mid, ink, 2)
        limb((hip[0] + 14, hip[1] - 4), (hip[0] + 24, hip[1] + 16), 4, light)
        d.ellipse(((hip[0] + 11) * S, (hip[1] - 8) * S, (hip[0] + 19) * S, (hip[1] - 1) * S), outline=ink, fill=light, width=S)
        # emblema de engranaje en el pecho
        gx, gy = sho[0], sho[1] + 24
        for k in range(8):
            a = k / 8 * math.tau + ph * 0.25
            d.ellipse(((gx + math.cos(a) * 8 - 2) * S, (gy + math.sin(a) * 8 - 2) * S, (gx + math.cos(a) * 8 + 2) * S, (gy + math.sin(a) * 8 + 2) * S), fill=shadow)
        d.ellipse(((gx - 6) * S, (gy - 6) * S, (gx + 6) * S, (gy + 6) * S), fill=light, outline=ink, width=S)
        d.ellipse(((gx - 2) * S, (gy - 2) * S, (gx + 2) * S, (gy + 2) * S), fill=ink)
        # linterna del hombro
        lx, ly = sho[0] + 15, sho[1] + 1
        panel((lx - 4, ly - 4, lx + 5, ly + 4), shadow, ink, 2)
        d.ellipse(((lx + 3) * S, (ly - 2) * S, (lx + 8) * S, (ly + 3) * S), fill=shine)

    if char == "ingeniero" and pose.get("spark"):
        fx = Image.new("RGBA", img.size, (0, 0, 0, 0))
        fd = ImageDraw.Draw(fx)
        wx, wy = pose.get("spark_at", right_wrist)
        n = pose["spark"]
        for k in range(n):
            a = k / n * math.tau + pose.get("t", 0) * 2
            ln = 12 + (k % 3) * 6
            fd.line(P((wx + math.cos(a) * 5, wy + math.sin(a) * 5), (wx + math.cos(a) * (5 + ln), wy + math.sin(a) * (5 + ln))), fill=(255, 255, 255, 230), width=2 * S)
        fd.ellipse(((wx - 7) * S, (wy - 7) * S, (wx + 7) * S, (wy + 7) * S), fill=(255, 255, 255, 120))
        fx = fx.filter(ImageFilter.GaussianBlur(0.6 * S))
        img = Image.alpha_composite(img, fx)
        d = ImageDraw.Draw(img)
    if char == "titan" and pose.get("quake"):
        fx = Image.new("RGBA", img.size, (0, 0, 0, 0))
        fd = ImageDraw.Draw(fx)
        q = pose["quake"]
        gx = px + 26 + q * 0.4
        for k in range(4):
            rx, ry = q * (0.5 + k * 0.32), 5 + k * 3
            fd.ellipse(((gx - rx) * S, (py - ry) * S, (gx + rx) * S, (py + ry) * S), outline=(255, 255, 255, int(235 - k * 55)), width=int((3.5 - k * 0.7) * S))
        for k, ang in enumerate((-0.35, -0.12, 0.1, 0.3)):
            x0 = gx - 8 + k * 6
            fd.line(P((x0, py), (x0 + 24 + k * 5, py - 6 - k * 5), (x0 + 36 + k * 6, py - 4 - k * 6)), fill=(255, 255, 255, 220), width=2 * S)
        wx, wy = right_wrist
        fd.ellipse(((wx - 12) * S, (wy - 12) * S, (wx + 12) * S, (wy + 12) * S), fill=(255, 255, 255, 110))
        for k in range(8):
            a = k / 8 * math.tau
            fd.line(P((wx + math.cos(a) * 9, wy + math.sin(a) * 9), (wx + math.cos(a) * 17, wy + math.sin(a) * 17)), fill=(255, 255, 255, 220), width=2 * S)
        fx = fx.filter(ImageFilter.GaussianBlur(0.6 * S))
        img = Image.alpha_composite(img, fx)
        d = ImageDraw.Draw(img)
    if char == "cronos" and pose.get("ripple"):
        fx = Image.new("RGBA", img.size, (0, 0, 0, 0))
        fd = ImageDraw.Draw(fx)
        wx, wy = right_wrist
        for k in range(4):
            r = pose["ripple"] * (0.35 + k * 0.28)
            fd.ellipse(((wx - r) * S, (wy - r) * S, (wx + r) * S, (wy + r) * S), outline=(255, 255, 255, int(230 - k * 55)), width=int((3 - k * 0.5) * S))
        for k in range(12):
            a = k / 12 * math.tau
            r = pose["ripple"] * 0.35
            fd.line(P((wx + math.cos(a) * r, wy + math.sin(a) * r), (wx + math.cos(a) * r * 1.5, wy + math.sin(a) * r * 1.5)), fill=(255, 255, 255, 200), width=S)
        fx = fx.filter(ImageFilter.GaussianBlur(0.5 * S))
        img = Image.alpha_composite(img, fx)
        d = ImageDraw.Draw(img)
    if char in ("filo", "claudius") and pose.get("slash"):
        fx = Image.new("RGBA", img.size, (0, 0, 0, 0))
        fd = ImageDraw.Draw(fx)
        rad = pose["slash"]
        for (cx_off, cy_off, a0, a1) in pose.get("slash_arcs", [(12, -80, 300, 50)]):
            for k in range(5):
                r = rad * (1.0 - k * 0.08)
                fd.arc([(px + cx_off - r) * S, (py + cy_off - r) * S, (px + cx_off + r) * S, (py + cy_off + r) * S],
                       a0, a1, fill=(255, 255, 255, int(235 - k * 48)), width=int((8 - k * 1.4) * S))
        fx = fx.filter(ImageFilter.GaussianBlur(0.8 * S))
        img = Image.alpha_composite(img, fx)
        d = ImageDraw.Draw(img)
    elif pose.get("slash"):
        radius = pose["slash"]
        d.arc([(px+8)*S, (py-132)*S, (px+8+radius*2)*S, (py-132+radius*2+35)*S],
              280, 80, fill=shine, width=6*S)
    out = img.resize((w, h), Image.LANCZOS)
    if char == "cronos" and pose.get("echo"):
        # ecos: copias desfasadas hacia atrás, cada vez más tenues
        comp = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        for k in (2, 1):
            e = draw_figure(char, w, h, dict(pose, echo=0, ripple=0), pivot)
            a = e.getchannel("A").point(lambda v, f=0.22 * (3 - k): int(v * f))
            e.putalpha(a)
            comp.alpha_composite(e, (-14 * k, 0))
        comp.alpha_composite(out)
        out = comp
    return out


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
        "idle": ([fig({"bob": b, "arm": 0.55 + b * 0.02, "t": k / 4}) for k, b in enumerate((0, -1.5, -2.5, -1.5))], 6, True),
        "walk": ([fig({"bob": -abs(math.sin(i / 6 * math.pi)) * 3, "feet": (-12 + 18 * math.sin(i / 6 * 2 * math.pi), 12 - 18 * math.sin(i / 6 * 2 * math.pi)),
                       "lift": (max(0, 8 * math.sin(i / 6 * 2 * math.pi)), max(0, -8 * math.sin(i / 6 * 2 * math.pi))), "lean": 4, "t": i / 6}) for i in range(6)], 12, True),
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
                if char == "filo":
                    # estela propia: tajo recto, tajo ascendente, giro y X final
                    arcs = {"ataque_1": [(12, -80, 300, 50)], "ataque_2": [(6, -70, 250, 20)],
                            "ataque_3": [(4, -84, 290, 80), (4, -84, 100, 270)],
                            "ulti": [(10, -92, 240, 60), (10, -70, 300, 120)]}[slot]
                    pose["slash"] = {"ataque_1": 40, "ataque_2": 44, "ataque_3": 46, "ulti": 50}[slot]
                    pose["slash_arcs"] = arcs
            if char == "claudius":
                pose["t"] = f / n
                if slot == "ataque_1":      # estocada recta: el brazo se estira sin tajo
                    pose.pop("slash", None)
                    if t >= 0.4:
                        pose.update({"weapon_ang": -0.04, "weapon_len": 0.8, "lean": 10, "arm": -0.05, "arm_len": 28})
                elif slot == "ataque_2":    # lanzamiento de pilum: aparece en la mano al cargar y sale despedido
                    pose.pop("slash", None)
                    if t < 0.4:
                        pose.update({"pilum": True, "pilum_ang": -0.55, "arm": -2.4 + t * 2.0})
                    elif t < 0.55:
                        pose.update({"pilum": True, "pilum_ang": -0.05, "arm": -0.1, "lean": 12})
                elif slot == "ataque_3":    # contraataque: postura de escudo con halo y luego réplica con tajo
                    if t < 0.6:
                        pose = {"guard": True, "counter": True, "lean": 3, "crouch": 4, "arm": -0.2, "t": f / n}
                    else:
                        pose.update({"slash": 44, "slash_arcs": [(10, -84, 300, 60)], "weapon_ang": -0.2, "lean": 10, "arm_len": 28, "weapon_len": 0.85})
                elif slot == "ulti":        # revisión final: espada al cielo y estallido de luz
                    if t < 0.4:
                        pose.update({"weapon_ang": -1.4, "arm": -2.4, "burst": 30 * (t / 0.4)})
                    else:
                        pose.update({"weapon_ang": -1.2 + 1.1 * ((t - 0.4) / 0.6), "burst": 60, "slash": 52,
                                     "slash_arcs": [(8, -90, 230, 70), (8, -70, 290, 130)]})
            if char in ("filo", "ingeniero", "cronos", "titan"):
                pose["t"] = f / n
            if char == "titan" and t >= 0.4:
                pose["quake"] = {"ataque_1": 22, "ataque_2": 30, "ataque_3": 38, "ulti": 56}[slot]
            if char == "cronos" and t >= 0.4:
                pose["echo"] = 1
                pose["ripple"] = {"ataque_1": 16, "ataque_2": 20, "ataque_3": 24, "ulti": 34}[slot]
            if char == "ingeniero" and t >= 0.4:
                pose["spark"] = {"ataque_1": 6, "ataque_2": 8, "ataque_3": 10, "ulti": 14}[slot]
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
    "claudius": [("marfil", "Marfil", "#f1e6cf"), ("noche", "Noche", "#7d6a8f")],
}
PITCH = {"arcano": 1.0, "filo": 0.85, "ingeniero": 0.7, "sombra": 1.25, "cronos": 0.92, "titan": 0.58, "claudius": 0.8}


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
