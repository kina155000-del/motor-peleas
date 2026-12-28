#!/usr/bin/env python3
"""Genera los fondos SVG de los escenarios y los JSON de los mapas nuevos.

Uso: python3 tools/gen_stages.py
El arte es determinista (misma semilla por mapa). Solo usa formas que Godot
importa sin problemas: rect, circle, ellipse, path y degradados lineales/radiales.
Lienzo 1280x720; el suelo del juego está en y=600.
"""
import json
import math
import random
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "assets" / "stages"
STAGES = ROOT / "stages"
W, H = 1280, 720


class Svg:
    def __init__(self, seed):
        self.rng = random.Random(zlib.crc32(seed.encode()))
        self.defs, self.body, self.n = [], [], 0

    def grad(self, stops, radial=False):
        self.n += 1
        gid = f"g{self.n}"
        s = "".join(f'<stop offset="{o}" stop-color="{c}" stop-opacity="{a}"/>' for o, c, a in stops)
        tag, attrs = ("radialGradient", "") if radial else ("linearGradient", ' x1="0" y1="0" x2="0" y2="1"')
        self.defs.append(f'<{tag} id="{gid}"{attrs}>{s}</{tag}>')
        return f"url(#{gid})"

    def rect(self, x, y, w, h, fill, op=1.0, rx=0):
        self.body.append(f'<rect x="{x:.0f}" y="{y:.0f}" width="{w:.0f}" height="{h:.0f}" rx="{rx}" fill="{fill}" opacity="{op}"/>')

    def circle(self, x, y, r, fill, op=1.0):
        self.body.append(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{r:.1f}" fill="{fill}" opacity="{op}"/>')

    def ellipse(self, x, y, rx, ry, fill, op=1.0):
        self.body.append(f'<ellipse cx="{x:.0f}" cy="{y:.0f}" rx="{rx:.0f}" ry="{ry:.0f}" fill="{fill}" opacity="{op}"/>')

    def path(self, d, fill="none", op=1.0, stroke="none", width=0):
        self.body.append(f'<path d="{d}" fill="{fill}" opacity="{op}" stroke="{stroke}" stroke-width="{width}" stroke-linecap="round"/>')

    def poly(self, pts, fill, op=1.0):
        self.path("M" + " L".join(f"{x:.0f} {y:.0f}" for x, y in pts) + "Z", fill, op)

    def line(self, x1, y1, x2, y2, color, width=2, op=1.0):
        self.path(f"M{x1:.0f} {y1:.0f}L{x2:.0f} {y2:.0f}", "none", op, color, width)

    # --- piezas reutilizables -------------------------------------------
    def sky(self, top, mid, bottom):
        self.rect(0, 0, W, H, self.grad([(0, top, 1), (0.55, mid, 1), (1, bottom, 1)]))

    def glow(self, x, y, r, color, op=0.6):
        self.circle(x, y, r, self.grad([(0, color, op), (1, color, 0)], radial=True))

    def orb(self, x, y, r, color, halo=None):
        self.glow(x, y, r * 3, halo or color, 0.45)
        self.circle(x, y, r, color, 0.95)

    def stars(self, n, max_y=380, color="#ffffff"):
        r = self.rng
        for _ in range(n):
            self.circle(r.uniform(0, W), r.uniform(0, max_y), r.choice([0.8, 1, 1.4, 2]), color, round(r.uniform(0.25, 0.9), 2))

    def ridge(self, base, amp, step, color, op=1.0, jag=True):
        r = self.rng
        pts = [(x, base - r.uniform(0, amp)) for x in range(-step, W + step * 2, step)]
        if jag:
            d = "M" + " L".join(f"{x:.0f} {y:.0f}" for x, y in pts)
        else:
            d = f"M{pts[0][0]} {pts[0][1]:.0f}"
            for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
                d += f" Q{(x0 + x1) / 2:.0f} {y0:.0f} {x1:.0f} {y1:.0f}"
        self.path(d + f" L{W + step} {H} L{-step} {H}Z", color, op)

    def cloud(self, x, y, s, color="#ffffff", op=0.5):
        for dx, dy, rx, ry in [(0, 0, 70, 22), (-48, 8, 45, 16), (46, 6, 56, 18), (6, -14, 40, 24)]:
            self.ellipse(x + dx * s, y + dy * s, rx * s, ry * s, color, op)

    def skyline(self, base, lo, hi, color, win=None, op=1.0, density=0.3):
        r, x = self.rng, -10
        while x < W:
            w, h = r.randint(46, 110), r.randint(lo, hi)
            self.rect(x, base - h, w, h + H - base, color, op)
            if r.random() < 0.35:
                self.line(x + w / 2, base - h, x + w / 2, base - h - r.randint(14, 46), color, 3, op)
            if win:
                for wy in range(int(base - h) + 12, base - 8, 18):
                    for wx in range(x + 8, x + w - 10, 15):
                        if r.random() < density:
                            self.rect(wx, wy, 6, 8, r.choice(win), 0.8)
            x += w + r.randint(0, 8)

    def column(self, x, top, w, fill, cap):
        self.rect(x, top, w, H - top, fill)
        self.rect(x - 10, top - 14, w + 20, 18, cap)
        for k in range(1, 4):
            self.line(x + w * k / 4, top + 12, x + w * k / 4, 600, cap, 2, 0.35)

    def motes(self, n, color, y0, y1, r0=1.5, r1=3.5):
        r = self.rng
        for _ in range(n):
            self.circle(r.uniform(0, W), r.uniform(y0, y1), r.uniform(r0, r1), color, round(r.uniform(0.3, 0.8), 2))

    def island(self, x, w, y, rock, grass, depth=110):
        r = self.rng
        pts = [(x, y + 6), (x + w, y + 6)]
        for i in range(6, -1, -1):
            px = x + w * i / 6
            bulge = math.sin(math.pi * i / 6)
            pts.append((px, y + 22 + depth * bulge * r.uniform(0.65, 1.0)))
        self.poly(pts, rock)
        self.rect(x, y, w, 30, grass, 0.9)

    def save(self, name):
        # Velo inferior suave: separa a los luchadores del decorado.
        self.rect(0, 380, W, 340, self.grad([(0, "#000000", 0), (0.65, "#000000", 0.22), (1, "#000000", 0.22)]))
        svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">'
               f'<defs>{"".join(self.defs)}</defs>{"".join(self.body)}</svg>\n')
        (ART / f"{name}.svg").write_text(svg)


# ======================================================================
# Fondos
# ======================================================================
def arena(s):
    s.sky("#090f22", "#1d2150", "#4a3170")
    s.stars(130)
    s.orb(1000, 140, 56, "#f4e9c8", "#9d8cff")
    s.ridge(470, 130, 150, "#1b2147")
    for side in (0, 1):
        for row in range(5):
            y = 420 + row * 34
            x0 = 0 if side == 0 else 880 + row * 26
            s.rect(x0, y, 400 - row * 26, 34, "#171b36" if row % 2 else "#21264a")
            for i in range((400 - row * 26) // 20):
                s.circle(x0 + 10 + i * 20, y + 4, 6, s.rng.choice(["#3b3f6e", "#514a80", "#2e3560"]))
    for x in (230, 1050):
        s.line(x, 560, x, 170, "#2b3158", 10)
        s.rect(x - 40, 150, 80, 30, "#353c6b", 1, 6)
        s.poly([(x - 30, 178), (x + 30, 178), (x + 190, 600), (x - 190, 600)], s.grad([(0, "#cfd8ff", 0.28), (1, "#cfd8ff", 0)]))
        for i in range(4):
            s.circle(x - 27 + i * 18, 165, 7, "#fff6d5")


def bosque(s):
    s.sky("#0c2622", "#2c6152", "#a7d29a")
    s.glow(640, 200, 360, "#e8ffc4", 0.5)
    for base, color, th in [(470, "#2f6450", 20), (530, "#214d3d", 34), (600, "#163a2e", 56)]:
        x = -20
        while x < W:
            if not (th > 40 and 420 < x < 860):
                top = base - s.rng.randint(230, 400)
                s.rect(x, top + 60, th * 0.45, H - top, color)
                for k in range(5):
                    s.ellipse(x + th * 0.2 + s.rng.randint(-35, 35), top + 40 + s.rng.randint(-35, 45), th * 1.5, th, color)
            x += s.rng.randint(90, 160)
        s.ridge(base + 40, 40, 90, color, 1, False)
    s.glow(640, 590, 150, "#7dffb0", 0.6)
    s.motes(70, "#e6ff9a", 200, 570)


def volcan(s):
    s.sky("#1c070a", "#6e1a14", "#e2571f")
    s.glow(640, 150, 300, "#ff8a2a", 0.7)
    for x, y, sc in [(610, 110, 1.6), (700, 80, 2.0), (560, 60, 1.8), (770, 40, 2.3)]:
        s.cloud(x, y, sc, "#2b1718", 0.75)
    s.poly([(180, 620), (560, 205), (600, 232), (650, 200), (712, 225), (1110, 620)], "#321110")
    for d in ["M575 222 C560 300 600 340 555 420 S520 520 470 600", "M660 214 C690 290 650 360 720 430 S760 540 830 600"]:
        s.path(d, "none", 0.45, "#ff5a1c", 20)
        s.path(d, "none", 1, "#ffc24a", 6)
    s.ridge(540, 120, 110, "#210b0c")
    s.motes(110, "#ffb347", 80, 590, 1, 3)


def hielo(s):
    s.sky("#08152a", "#1f4e75", "#9fd4ee")
    s.stars(90, 260)
    for i, c in enumerate(["#59ffc8", "#57c8ff", "#a98bff"]):
        y = 90 + i * 45
        s.path(f"M-20 {y + 80} C260 {y - 70} 470 {y + 110} 720 {y} S1100 {y - 30} 1300 {y + 30}", "none", 0.22, c, 40 - i * 8)
    for base, amp, color in [(480, 210, "#4f81a8"), (560, 170, "#2f5f86")]:
        pts = [(-40, base)]
        x = -40
        while x < W:
            w = s.rng.randint(180, 300)
            peak = (x + w / 2, base - s.rng.uniform(amp * 0.45, amp))
            pts += [peak, (x + w, base)]
            s.poly([(x, base), peak, (x + w, base), (x + w, H), (x, H)], color)
            s.poly([peak, (peak[0] + w * 0.14, peak[1] + 52), (peak[0] + 5, peak[1] + 34), (peak[0] - w * 0.14, peak[1] + 55)], "#eefaff", 0.85)
            x += w - 30
    s.ridge(575, 45, 60, "#86c2dd")
    s.motes(120, "#ffffff", 0, 590, 0.8, 2.4)


def vacio(s):
    s.sky("#04030b", "#140c2b", "#34205a")
    s.stars(260, 600)
    for x, y, r, c in [(280, 220, 300, "#7a3cff"), (980, 340, 340, "#2b7bff"), (660, 120, 220, "#ff4fa3")]:
        s.glow(x, y, r, c, 0.3)
    s.orb(1010, 170, 92, "#3a2b6e", "#8a6cff")
    s.path("M850 205 C930 250 1110 180 1170 120", "none", 0.8, "#c9b6ff", 7)
    for _ in range(16):
        x, y, r = s.rng.uniform(0, W), s.rng.uniform(260, 560), s.rng.uniform(8, 36)
        s.poly([(x + r * math.cos(a) * s.rng.uniform(0.6, 1.2), y + r * math.sin(a) * s.rng.uniform(0.5, 1)) for a in [i * math.pi / 3.5 for i in range(7)]], "#261c46")


def pozo(s):
    s.sky("#07060d", "#1b1430", "#3b2a4f")
    for row in range(16):
        for col in range(-1, 15):
            x = col * 96 + (48 if row % 2 else 0)
            s.rect(x, row * 40, 92, 36, s.rng.choice(["#1d1830", "#221c37", "#191429"]), 0.9, 3)
    s.glow(640, 120, 420, "#b9a8ff", 0.28)
    s.poly([(560, 0), (720, 0), (900, 600), (380, 600)], s.grad([(0, "#d8ccff", 0.25), (1, "#d8ccff", 0)]))
    for x in (90, 250, 1030, 1190):
        for k in range(14):
            s.ellipse(x, k * 24 + 6, 6 if k % 2 else 10, 14, "#5b5478", 0.8)
    for x in (340, 940):
        s.glow(x, 330, 90, "#ffad5c", 0.7)
        s.rect(x - 6, 335, 12, 46, "#4a3b33")
        s.ellipse(x, 322, 9, 18, "#ffd27a")


def tormenta(s):
    s.sky("#080f1a", "#1f3247", "#55738a")
    for _ in range(26):
        s.cloud(s.rng.uniform(0, W), s.rng.uniform(20, 220), s.rng.uniform(1.0, 2.2), s.rng.choice(["#152334", "#1f3045", "#2b4059"]), 0.8)
    for x in (300, 990):
        pts, y, px = [(x, 130)], 130, x
        while y < 500:
            y += s.rng.randint(40, 75)
            px += s.rng.randint(-45, 45)
            pts.append((px, y))
        d = "M" + " L".join(f"{a} {b}" for a, b in pts)
        s.path(d, "none", 0.3, "#9fd8ff", 16)
        s.path(d, "none", 1, "#effaff", 3)
    s.ridge(530, 110, 140, "#172737")
    s.ridge(585, 60, 90, "#0f1c29")
    for _ in range(170):
        x, y = s.rng.uniform(0, W + 80), s.rng.uniform(0, 590)
        s.line(x, y, x - 9, y + 24, "#b7d9f0", 1, 0.35)


def atardecer(s):
    s.sky("#2a1638", "#a8486a", "#ffb261")
    s.orb(640, 400, 110, "#ffd48a", "#ff8c5a")
    for k in range(5):
        s.rect(520, 412 + k * 22, 240, 3 + k, "#d9706a", 0.75)
    for x, y, sc in [(220, 150, 1.3), (900, 110, 1.0), (1120, 240, 1.4), (420, 270, 0.8)]:
        s.cloud(x, y, sc, "#ff9c7a", 0.45)
    s.ridge(500, 90, 170, "#7a3756", 1, False)
    s.ridge(560, 70, 130, "#4e2545", 1, False)
    for x, h in [(110, 260), (190, 200), (1140, 280), (1060, 190)]:
        s.path(f"M{x} 600 Q{x + 18} {600 - h / 2} {x + 6} {600 - h}", "none", 1, "#2a1330", 12)
        for a in range(6):
            ang = math.pi + a * math.pi / 5
            ex, ey = x + 6 + math.cos(ang) * 78, 600 - h + math.sin(ang) * 38
            s.path(f"M{x + 6} {600 - h} Q{(x + 6 + ex) / 2:.0f} {ey - 30:.0f} {ex:.0f} {ey + 18:.0f}", "none", 1, "#2a1330", 9)


def plataformas(s):
    s.sky("#0b1730", "#274a72", "#7fa6c4")
    s.stars(50, 200)
    s.orb(1040, 130, 50, "#d8eaff")
    s.skyline(520, 90, 260, "#2a4666", ["#a9d8ff"], 0.8, 0.18)
    s.skyline(600, 70, 190, "#152840", ["#ffd98a", "#8fe8ff"], 1, 0.25)


def distrito_plataformas(s):
    s.sky("#12275a", "#3f7fc0", "#b5e4f5")
    for x, y, sc in [(180, 120, 1.2), (690, 80, 0.9), (1100, 190, 1.4)]:
        s.cloud(x, y, sc, "#ffffff", 0.35)
    s.skyline(500, 120, 330, "#5a86b3", ["#d9f4ff"], 0.75, 0.2)
    s.skyline(600, 60, 220, "#24456e", ["#5eeaff", "#fff3a8"], 1, 0.28)
    for x in (140, 1090):
        s.rect(x, 300, 52, 300, "#1b3354")
        s.rect(x - 14, 284, 80, 26, "#2a4d78", 1, 5)
        s.glow(x + 26, 270, 46, "#5eeaff", 0.8)
    s.line(166, 300, 1116, 300, "#5eeaff", 2, 0.35)


def estacion_espacial(s):
    s.sky("#030617", "#0a1a40", "#184b82")
    s.stars(220, 520)
    s.glow(640, 760, 620, "#4bbcff", 0.6)
    s.circle(640, 1120, 660, s.grad([(0, "#3b8fd8", 1), (0.2, "#123b70", 1), (1, "#0a1c3c", 1)]))
    s.orb(190, 140, 46, "#ffe9c4")
    for x in (40, 1010):
        s.rect(x, 210, 230, 8, "#6c7fa8")
        for i in range(6):
            s.rect(x + i * 39, 150, 34, 56, "#1d4f8f")
            s.rect(x + i * 39, 222, 34, 56, "#1d4f8f")
    s.path("M250 600 C250 180 1030 180 1030 600", "none", 0.9, "#2d3d66", 26)
    s.path("M250 600 C250 180 1030 180 1030 600", "none", 0.8, "#4bdfff", 3)
    for i in range(1, 8):
        x = 250 + i * 97
        t = (x - 250) / 780
        s.line(x, 600, x, 600 - 1260 * t * (1 - t), "#2d3d66", 6, 0.8)


def fabrica_lava(s):
    s.sky("#16080d", "#4c1614", "#b23a1e")
    s.skyline(470, 80, 240, "#2a0f12", ["#ff9a3c"], 0.9, 0.12)
    for x in (170, 420, 860, 1110):
        s.rect(x, 0, 54, 600, "#35191a")
        for y in range(70, 600, 130):
            s.rect(x - 8, y, 70, 18, "#57302a")
    s.line(0, 130, W, 130, "#3f2220", 34)
    for x in (320, 960):
        s.poly([(x - 90, 170), (x + 90, 170), (x + 55, 280), (x - 55, 280)], "#4a2a24")
        s.ellipse(x, 172, 86, 16, "#ffb02e")
        s.glow(x, 180, 130, "#ff6a1c", 0.55)
        s.line(x, 280, x, 600, "#ff7a1c", 14, 0.75)
        s.line(x, 280, x, 600, "#ffd36a", 4, 0.9)
    s.glow(640, 640, 700, "#ff5b16", 0.55)
    s.motes(80, "#ffb347", 150, 590, 1, 3)


def templo_ruinas(s):
    s.sky("#111336", "#453c7c", "#c9826d")
    s.stars(80, 280)
    s.orb(985, 150, 66, "#ffe1b1")
    s.ridge(470, 170, 170, "#2b2a55")
    for k in range(4):
        s.rect(440 + k * 36, 470 - k * 55, 400 - k * 72, 130 + k * 55 - k * 0, "#3a3563", 0.9)
    s.poly([(560, 305), (640, 240), (720, 305)], "#3a3563")
    s.glow(640, 440, 90, "#ffb36a", 0.7)
    s.rect(615, 410, 50, 190, "#17152f", 1, 22)
    for x, top in [(70, 220), (230, 340), (980, 320), (1140, 200)]:
        s.column(x, top, 70, "#625a80", "#8c7fa6")
    for x in (130, 1150):
        s.glow(x, 520, 100, "#ff8a3d", 0.8)
    s.ridge(600, 30, 70, "#232244")


def trampa_mortal(s):
    s.sky("#130b1f", "#3a1f3f", "#6b3550")
    for row in range(12):
        for col in range(-1, 11):
            s.rect(col * 132 + (66 if row % 2 else 0), row * 50, 128, 46, s.rng.choice(["#2c1b33", "#33203a", "#271730"]), 0.85, 3)
    for x in (250, 640, 1030):
        s.rect(x - 46, 0, 92, 52, "#1c1023")
        s.line(x, 40, x, 210, "#8f7d97", 4)
        s.circle(x, 260, 62, "#8c8ea6")
        for i in range(16):
            a = i * math.pi / 8
            s.poly([(x + 60 * math.cos(a - 0.16), 260 + 60 * math.sin(a - 0.16)), (x + 88 * math.cos(a), 260 + 88 * math.sin(a)), (x + 60 * math.cos(a + 0.16), 260 + 60 * math.sin(a + 0.16))], "#b9bbd0")
        s.circle(x, 260, 17, "#4a3b57")
    s.glow(640, 620, 640, "#ff3d6a", 0.35)


def laboratorio_cinetico(s):
    s.sky("#061226", "#0f3350", "#1d6480")
    for x in range(0, W + 1, 80):
        s.line(x, 0, x, 600, "#5eeaff", 1, 0.12)
    for y in range(0, 601, 60):
        s.line(0, y, W, y, "#5eeaff", 1, 0.12)
    s.glow(640, 250, 300, "#54eaff", 0.45)
    for r, w in [(170, 12), (125, 4), (80, 8)]:
        s.path(f"M{640 - r} 250 a{r} {r} 0 1 0 {2 * r} 0 a{r} {r} 0 1 0 {-2 * r} 0", "none", 0.75, "#3fc8e0", w)
    s.circle(640, 250, 34, "#d9fbff")
    for x in (70, 190, 1020, 1140):
        s.rect(x, 280, 70, 300, "#0d2a40", 1, 30)
        s.rect(x + 10, 310, 50, 240, "#35e0c8", 0.28, 22)
        for _ in range(7):
            s.circle(x + s.rng.uniform(18, 52), s.rng.uniform(330, 530), s.rng.uniform(2, 6), "#b9fff2", 0.7)
    s.line(0, 110, W, 110, "#16405c", 22)


def puente_aereo(s):
    s.sky("#3d86b5", "#93cbd8", "#e4f2d8")
    s.orb(1020, 115, 52, "#fff0bd")
    for x, y, sc in [(230, 130, 1.1), (600, 200, 0.8), (900, 270, 1.0)]:
        s.cloud(x, y, sc, "#ffffff", 0.6)
    s.ridge(500, 200, 130, "#7fada0")
    s.ridge(600, 110, 100, "#4f8a72")
    for x in range(40, W, 160):
        s.cloud(x, 700, 1.6, "#f2fbff", 0.75)
    # riscos con los postes que sostienen el puente
    for x0, x1, edge in [(0, 118, 118), (1162, 1280, 1162)]:
        face = [(x0, 548), (x1, 556), (x1 - 14 if x0 == 0 else x1, 610), (x1 - 4 if x0 == 0 else x1, 655), (x1 - 34 if x0 == 0 else x1, 720),
                (x0 if x0 == 0 else x0 + 34, 720), (x0 if x0 == 0 else x0 + 4, 655), (x0 if x0 == 0 else x0 + 14, 610)]
        s.poly(face, "#3b5248")
        s.ellipse((x0 + x1) / 2, 556, 68, 16, "#5c8a5a")
        s.rect(edge - 9, 455, 18, 100, "#5a3d27", 1, 4)
    # pasamanos, tirantes y cuerdas entre los tramos de tablones
    s.path("M118 462 Q640 640 1162 462", "none", 1, "#6d5036", 6)
    for x in range(180, 1110, 58):
        t = (x - 118) / 1044
        hand = 462 + 356 * t * (1 - t)
        deck = 535 if 530 <= x <= 770 else 570
        if hand < deck:
            s.line(x, hand, x, deck, "#8a6a47", 3, 0.9)
    for x0, y0, x1, y1 in [(118, 548, 150, 572), (410, 576, 530, 541), (770, 541, 890, 576), (1130, 572, 1162, 548)]:
        s.path(f"M{x0} {y0} Q{(x0 + x1) / 2} {max(y0, y1) + 22} {x1} {y1}", "none", 1, "#6d5036", 5)
    for x, y, w in [(150, 570, 260), (530, 535, 240), (890, 570, 240)]:
        for k in range(x, x + w - 10, 26):
            s.rect(k, y + 12, 22, 24, "#5a3d27", 1, 3)


def isla_flotante(s):
    s.sky("#2f7fc9", "#8fd0f0", "#eefbff")
    s.orb(1030, 130, 58, "#fff7c8")
    for x, y, sc in [(170, 170, 1.5), (760, 230, 1.1), (1120, 320, 1.4), (430, 90, 0.8)]:
        s.cloud(x, y, sc, "#ffffff", 0.65)
    # islas lejanas: pequeñas y pálidas para no confundirlas con plataformas
    for x, y, w in [(60, 290, 90), (1140, 240, 100), (590, 170, 70)]:
        s.island(x, w, y, "#a9d3e8", "#b5dfc4", 40)
    s.ridge(700, 60, 110, "#ffffff", 0.8, False)
    s.island(160, 960, 600, "#3f5d63", "#3f8a63", 112)
    for x in (260, 420, 860, 1010):
        s.line(x, 626, x + s.rng.randint(-14, 14), 626 + s.rng.randint(30, 62), "#7fc59b", 4, 0.8)


def azoteas_neon(s):
    s.sky("#0a0620", "#2a1150", "#76206a")
    s.orb(200, 130, 60, "#ff9ad5", "#ff3dc0")
    s.skyline(470, 130, 330, "#241247", ["#c48bff"], 0.85, 0.15)
    s.skyline(600, 80, 240, "#130a2c", ["#ff4fd8", "#3df5ff", "#ffe66d"], 1, 0.2)
    for x, y, w, h, c in [(150, 290, 46, 190, "#ff3dc0"), (540, 250, 190, 60, "#3df5ff"), (1070, 270, 56, 210, "#ffe66d")]:
        s.glow(x + w / 2, y + h / 2, max(w, h), c, 0.35)
        s.rect(x, y, w, h, "#150c30", 0.95, 8)
        s.path(f"M{x} {y}h{w}v{h}h{-w}Z", "none", 1, c, 4)
        if h > w:
            for k in range(y + 20, y + h - 20, 34):
                s.rect(x + 12, k, w - 24, 18, c, 0.85, 3)
        else:
            for k in range(x + 20, x + w - 20, 30):
                s.circle(k + 6, y + h / 2, 9, c, 0.85)
    for _ in range(130):
        x, y = s.rng.uniform(0, W + 60), s.rng.uniform(0, 590)
        s.line(x, y, x - 6, y + 20, "#bfa8ff", 1, 0.3)


def dojo_cerezos(s):
    s.sky("#3b2350", "#d9708e", "#ffd9b0")
    s.orb(640, 190, 104, "#fff1cf", "#ffc2a0")
    s.poly([(250, 520), (560, 215), (612, 245), (650, 205), (720, 250), (1030, 520)], "#7a4f7e", 0.75)
    s.ridge(520, 60, 160, "#5a3760", 1, False)
    s.rect(400, 440, 480, 160, "#3a2038")
    for x in range(420, 880, 75):
        s.rect(x, 450, 56, 130, "#ffdca8", 0.75)
        s.line(x + 28, 450, x + 28, 580, "#5a2f3c", 3)
    s.path("M340 446 Q480 430 510 372 L770 372 Q800 430 940 446 L940 462 L340 462Z", "#22122b")
    s.path("M440 376 Q540 362 560 318 L720 318 Q740 362 840 376Z", "#22122b")
    for side, x in [(1, 80), (-1, 1200)]:
        s.path(f"M{x} 600 C{x + 30 * side} 480 {x - 30 * side} 390 {x + 40 * side} 270", "none", 1, "#35182a", 34)
        s.path(f"M{x + 6 * side} 400 Q{x + 90 * side} 350 {x + 170 * side} 345", "none", 1, "#35182a", 14)
        for _ in range(150):
            cx = x + side * s.rng.gauss(75, 75)
            s.circle(cx, s.rng.gauss(245, 55), s.rng.uniform(10, 24), s.rng.choice(["#ffb0cb", "#ff8fb4", "#ffd2e0"]), 0.85)
    s.motes(100, "#ffc4d8", 60, 590, 2, 4.5)


def dunas_coloso(s):
    s.sky("#2d4f86", "#d99a70", "#ffe2a0")
    s.orb(240, 160, 66, "#fff4d0", "#ffb25a")
    s.ridge(480, 80, 220, "#c9835a", 0.8, False)
    # coloso caído: cabeza y mano asomando en la arena
    s.path("M780 540 C770 330 860 250 950 260 C1055 272 1100 380 1075 540Z", "#8d6a55")
    s.path("M800 345 Q940 300 1078 365", "none", 1, "#6b4d42", 22)
    for x in (875, 990):
        s.ellipse(x, 405, 32, 15, "#2e1f22")
        s.glow(x, 405, 34, "#66ffe0", 0.85)
    s.path("M932 420 L918 490 L952 490", "none", 1, "#6b4d42", 10)
    for x, h in [(320, 170), (362, 215), (406, 205), (448, 150)]:
        s.rect(x, 560 - h, 32, h, "#8d6a55", 1, 16)
    s.ridge(550, 60, 180, "#d99c5e", 1, False)
    s.ridge(605, 35, 130, "#b87a46", 1, False)
    s.motes(90, "#fff0c4", 350, 595, 0.8, 2.2)


def fondo_abisal(s):
    s.sky("#1a7ea0", "#0b3a62", "#04112b")
    for x in (120, 390, 700, 980):
        s.poly([(x, 0), (x + 90, 0), (x + 250, 600), (x + 60, 600)], s.grad([(0, "#bff6ff", 0.22), (1, "#bff6ff", 0)]))
    s.ridge(520, 140, 120, "#0b2c4a", 0.9)
    s.path("M760 500 C820 420 1010 420 1100 500 L1150 470 L1140 560 L1090 530 C1000 600 840 590 760 500Z", "#07203a")
    s.circle(815, 490, 9, "#9ffff0", 0.9)
    for _ in range(26):
        x = s.rng.choice([s.rng.uniform(0, 330), s.rng.uniform(950, W)])
        h, c = s.rng.uniform(90, 260), s.rng.choice(["#1f7a63", "#155e59", "#2b8a5a"])
        s.path(f"M{x:.0f} 600 q30 {-h / 4:.0f} 0 {-h / 2:.0f} t0 {-h / 2:.0f}", "none", 0.9, c, 11)
    for x, c in [(150, "#ff6f91"), (300, "#ffa45c"), (1000, "#c57bff"), (1160, "#ff6f91")]:
        for dx, dy in [(-45, -80), (-15, -125), (25, -100), (50, -60)]:
            s.path(f"M{x} 600 Q{x + dx / 3:.0f} {600 + dy / 2:.0f} {x + dx} {600 + dy}", "none", 1, c, 13)
            s.glow(x + dx, 600 + dy, 24, c, 0.8)
    for x, y in [(420, 210), (650, 130), (230, 330)]:
        s.glow(x, y, 70, "#8ff6ff", 0.5)
        s.path(f"M{x - 34} {y} Q{x} {y - 55} {x + 34} {y}Z", "#b8f4ff", 0.7)
        for k in range(-24, 30, 12):
            s.path(f"M{x + k} {y} q10 24 0 46 t0 40", "none", 0.55, "#b8f4ff", 2)
    for _ in range(70):
        s.circle(s.rng.uniform(0, W), s.rng.uniform(40, 590), s.rng.uniform(2, 7), "#d5fbff", 0.35)


def glaciar_roto(s):
    s.sky("#101b3d", "#3d6c9e", "#cfeeff")
    s.stars(70, 220)
    s.orb(1050, 130, 48, "#f2fbff", "#8fd0ff")
    s.ridge(430, 220, 140, "#6d9cc4", 0.9)
    s.ridge(520, 150, 100, "#44749f")
    for x in (40, 180, 1060, 1200):
        h = s.rng.randint(180, 300)
        s.poly([(x - 50, 620), (x - 12, 620 - h), (x + 18, 620 - h + 46), (x + 55, 620)], "#9fd3ee", 0.85)
    s.rect(0, 610, W, 110, "#0c3050")
    for y in (640, 670, 700):
        for x in range(0, W, 90):
            s.path(f"M{x + (y % 40)} {y} q22 -9 45 0 t45 0", "none", 0.6, "#5ab4dc", 3)
    for x, w in [(150, 420), (710, 420)]:
        s.poly([(x, 606), (x + w, 606), (x + w - 45, 690), (x + w * 0.55, 712), (x + 40, 680)], "#b9e2f5")
        s.poly([(x + 60, 618), (x + w * 0.4, 690), (x + w * 0.3, 618)], "#8cc4e2")
    s.motes(110, "#ffffff", 0, 590, 0.8, 2.4)


def torre_reloj(s):
    s.sky("#1a1226", "#4a2f3c", "#b0713f")
    s.stars(60, 200)
    s.glow(640, 250, 380, "#ffd28a", 0.45)
    s.circle(640, 250, 215, "#e9d3a6", 0.92)
    s.path("M425 250 a215 215 0 1 0 430 0 a215 215 0 1 0 -430 0", "none", 1, "#6d4a2a", 18)
    for i in range(12):
        a = i * math.pi / 6
        s.line(640 + 170 * math.cos(a), 250 + 170 * math.sin(a), 640 + 196 * math.cos(a), 250 + 196 * math.sin(a), "#3a2418", 9)
    s.line(640, 250, 640, 105, "#3a2418", 9)
    s.line(640, 250, 735, 300, "#3a2418", 13)
    s.circle(640, 250, 16, "#3a2418")
    for x, y, r in [(150, 170, 110), (285, 310, 62), (1140, 200, 128), (975, 370, 55), (90, 440, 70)]:
        for i in range(14):
            a = i * math.pi / 7
            s.line(x + r * 0.8 * math.cos(a), y + r * 0.8 * math.sin(a), x + r * 1.08 * math.cos(a), y + r * 1.08 * math.sin(a), "#6b4930", r * 0.2)
        s.path(f"M{x - r * 0.75:.0f} {y} a{r * 0.75:.0f} {r * 0.75:.0f} 0 1 0 {r * 1.5:.0f} 0 a{r * 0.75:.0f} {r * 0.75:.0f} 0 1 0 {-r * 1.5:.0f} 0", "none", 1, "#7d5836", r * 0.22)
        s.circle(x, y, r * 0.2, "#7d5836")
    s.line(380, 0, 380, 600, "#2b1b1a", 16)
    s.line(900, 0, 900, 600, "#2b1b1a", 16)


def tren_expreso(s):
    s.sky("#18214a", "#9a5a7c", "#ffc58a")
    s.orb(930, 250, 70, "#ffe5b0", "#ff9d6a")
    s.ridge(440, 160, 190, "#6b4a72")
    s.ridge(510, 90, 130, "#47335a", 1, False)
    for x in range(20, W, 150):
        s.line(x, 560, x, 330, "#2a2040", 8)
        s.line(x - 26, 345, x + 26, 345, "#2a2040", 6)
    s.path("M0 345 " + " ".join(f"Q{x + 75} 372 {x + 150} 345" for x in range(20, W, 150)), "none", 0.8, "#2a2040", 2)
    for _ in range(60):
        x, y = s.rng.uniform(0, W), s.rng.uniform(180, 590)
        s.line(x, y, x + s.rng.uniform(40, 130), y, "#ffffff", 2, 0.2)
    for x, w in [(100, 300), (490, 300), (880, 300)]:
        s.rect(x, 612, w, 70, "#7a2f3d", 1, 8)
        for k in range(x + 22, x + w - 40, 56):
            s.rect(k, 626, 34, 30, "#ffd98a", 0.9, 4)
        for k in (x + 45, x + 90, x + w - 90, x + w - 45):
            s.circle(k, 688, 20, "#1a1524")
            s.circle(k, 688, 7, "#8b86a0")
    for x in (400, 790):
        s.rect(x, 650, 90, 12, "#1a1524")
    s.line(0, 710, W, 710, "#1a1524", 8)


def coliseo_dorado(s):
    s.sky("#2f6db5", "#8ec5ea", "#ffe6b3")
    for x, y, sc in [(230, 90, 1.0), (1000, 120, 1.2)]:
        s.cloud(x, y, sc, "#ffffff", 0.75)
    for tier, (y, color) in enumerate([(200, "#c99a5f"), (325, "#b9854d"), (450, "#a8743f")]):
        s.rect(0, y, W, 125, color)
        s.rect(0, y, W, 16, "#e2bd7f")
        for x in range(20 + tier * 14, W, 106):
            s.path(f"M{x} {y + 125}V{y + 66}a32 32 0 0 1 64 0V{y + 125}Z", "#4d3020")
            for _ in range(3):
                s.circle(x + s.rng.uniform(14, 50), y + s.rng.uniform(88, 112), 9, s.rng.choice(["#8a5a3b", "#c56b4a", "#6f7fa0", "#d9a55c"]), 0.9)
    for x in (190, 470, 810, 1090):
        s.line(x, 140, x, 205, "#6b4424", 6)
        s.poly([(x - 30, 205), (x + 30, 205), (x + 30, 335), (x, 305), (x - 30, 335)], "#a82f35")
        s.circle(x, 248, 15, "#f2c14e")
    s.glow(640, 300, 520, "#fff0b8", 0.25)


def ring_boxeo(s):
    s.sky("#07070d", "#15121f", "#2a1f2e")
    # público en gradas
    for row in range(8):
        y = 250 + row * 34
        for x in range(8 + (row % 2) * 17, W, 34):
            color = s.rng.choice(["#3a2f45", "#453650", "#2f3650", "#4a3a3f", "#39304a"])
            jy = y + s.rng.randint(-5, 5)
            s.ellipse(x, jy + 22, 15, 14, color)
            s.circle(x, jy, 9, color)
    for _ in range(26):
        x, y = s.rng.uniform(0, W), s.rng.uniform(250, 480)
        s.glow(x, y, 9, "#ffffff", 0.9)
    # focos y marcador
    for x in (280, 1000):
        s.rect(x - 70, 0, 140, 34, "#242433", 1, 6)
        for k in range(-45, 60, 30):
            s.circle(x + k, 34, 11, "#fff6d8")
        s.poly([(x - 60, 40), (x + 60, 40), (x + 290, 600), (x - 290, 600)], s.grad([(0, "#fff3d0", 0.2), (1, "#fff3d0", 0.02)]))
    s.rect(530, 30, 220, 100, "#191926", 1, 12)
    s.rect(545, 45, 85, 70, "#b92d38", 1, 6)
    s.rect(650, 45, 85, 70, "#2b5fc0", 1, 6)
    s.circle(640, 80, 8, "#ffd257")
    s.line(640, 0, 640, 30, "#2c2c3d", 8)
    # faldón del ring, cuerdas y esquinas acolchadas (roja y azul)
    s.rect(100, 560, 1080, 40, "#101018")
    for y, color in [(450, "#ff4b55"), (496, "#eef0f6"), (542, "#2f67c9")]:
        s.line(126, y, 1154, y, "#05050a", 12, 0.5)
        s.line(126, y - 2, 1154, y - 2, color, 7)
    for x in (400, 640, 880):
        s.line(x, 448, x, 542, "#c9ccd8", 4, 0.7)
    for x, pad in [(126, "#d8323c"), (1154, "#2f67c9")]:
        s.rect(x - 11, 420, 22, 180, "#8d93a6", 1, 5)
        s.rect(x - 20, 438, 40, 122, pad, 1, 14)
        s.circle(x, 420, 13, "#d9dce8")


def luna(s):
    s.sky("#010207", "#050a18", "#0d1426")
    s.glow(330, 420, 520, "#5a3f9e", 0.18)
    s.stars(420, 560)
    for _ in range(14):
        x, y = s.rng.uniform(40, W - 40), s.rng.uniform(30, 420)
        s.glow(x, y, 10, "#cfe0ff", 0.9)
        s.line(x - 7, y, x + 7, y, "#ffffff", 1, 0.7)
        s.line(x, y - 7, x, y + 7, "#ffffff", 1, 0.7)
    # planeta Tierra
    cx, cy, r = 930, 220, 150
    s.glow(cx, cy, r * 1.55, "#59b8ff", 0.75)
    s.circle(cx, cy, r, s.grad([(0, "#4aa8ee", 1), (0.6, "#1f6fc4", 1), (1, "#0c3a7a", 1)]))

    def land(points, color="#4f9d5d"):
        pts = [(cx + px * r, cy + py * r) for px, py in points]
        d = f"M{(pts[-1][0] + pts[0][0]) / 2:.0f} {(pts[-1][1] + pts[0][1]) / 2:.0f}"
        for (x0, y0), (x1, y1) in zip(pts, pts[1:] + pts[:1]):
            d += f" Q{x0:.0f} {y0:.0f} {(x0 + x1) / 2:.0f} {(y0 + y1) / 2:.0f}"
        s.path(d + "Z", color)

    # América del Norte y del Sur, y el borde de África
    land([(-0.72, -0.45), (-0.42, -0.72), (0.02, -0.66), (-0.08, -0.45), (0.08, -0.36), (-0.16, -0.2),
          (-0.2, -0.02), (-0.34, -0.16), (-0.52, -0.2)])
    land([(-0.2, 0.02), (0.02, 0.06), (0.28, 0.22), (0.16, 0.42), (0.02, 0.5), (-0.08, 0.82), (-0.18, 0.5),
          (-0.3, 0.2)])
    land([(0.56, -0.3), (0.78, -0.34), (0.92, -0.1), (0.82, 0.2), (0.66, 0.12), (0.5, -0.04)], "#7da65a")
    s.ellipse(cx - 6, cy - r * 0.88, r * 0.3, r * 0.08, "#eef8ff", 0.9)
    for dx, dy, rx, ry in [(-0.45, -0.3, 0.3, 0.05), (0.2, -0.52, 0.34, 0.06), (0.35, 0.02, 0.3, 0.045),
                           (-0.5, 0.42, 0.26, 0.05), (0.18, 0.66, 0.34, 0.055), (-0.1, -0.08, 0.2, 0.035)]:
        s.ellipse(cx + dx * r, cy + dy * r, rx * r, ry * r, "#ffffff", 0.6)
    # lado en sombra
    s.path(f"M{cx} {cy - r} A{r} {r} 0 0 1 {cx} {cy + r} A{r * 1.5:.0f} {r * 1.1:.0f} 0 0 0 {cx} {cy - r}Z", "#020616", 0.5)
    # horizonte lunar con montes y cráteres
    s.ridge(545, 90, 130, "#4c505e")
    s.ridge(590, 45, 80, "#6d7180")
    for x, y, rx in [(150, 585, 46), (430, 572, 28), (760, 590, 60), (1120, 578, 34)]:
        s.ellipse(x, y, rx, rx * 0.22, "#8b8f9e")
        s.ellipse(x, y + 2, rx * 0.72, rx * 0.14, "#474b58")
    # bandera y módulo de aterrizaje
    s.line(230, 578, 230, 470, "#c9ccd6", 5)
    s.rect(232, 472, 66, 40, "#e6e8ee")
    for k in range(3):
        s.rect(232, 480 + k * 12, 66, 5, "#c94b55")
    for x0, x1 in [(1062, 1035), (1118, 1145)]:
        s.line(x0, 535, x1, 580, "#b8bcc8", 5)
        s.ellipse(x1, 581, 13, 4, "#b8bcc8")
    s.rect(1055, 500, 70, 42, "#c9a449", 1, 4)
    s.poly([(1064, 500), (1072, 466), (1108, 466), (1116, 500)], "#b8bcc8")
    s.circle(1090, 483, 9, "#27314d")


def islas_cielo(s):
    s.sky("#4a3f9e", "#c488c9", "#ffd8b8")
    s.stars(60, 180)
    s.orb(640, 150, 62, "#fff0d8", "#ffc9e8")
    for _ in range(14):
        s.cloud(s.rng.uniform(0, W), s.rng.uniform(220, 480), s.rng.uniform(0.6, 1.4), "#ffe6f2", 0.4)
    for x, y, w in [(70, 300, 180), (1020, 270, 190), (560, 340, 160)]:
        s.island(x, w, y, "#80679f", "#9ed3a5", 70)
        s.line(x + w * 0.6, y, x + w * 0.6, y - 46, "#5a4270", 8)
        s.circle(x + w * 0.6, y - 58, 30, "#ff9fc0", 0.9)
    s.ridge(685, 70, 100, "#fbeaff", 0.85, False)
    for x, w, y in [(120, 300, 560), (500, 280, 600), (860, 300, 560)]:
        s.island(x, w, y, "#5a4675", "#5f9f7a", 95)


def falla_sismica(s):
    s.sky("#2a1a2e", "#8a3f35", "#e39a55")
    s.orb(980, 190, 55, "#ffd9a0", "#ff8a4a")
    for x, y, sc in [(200, 120, 1.4), (620, 90, 1.1), (880, 260, 1.6)]:
        s.cloud(x, y, sc, "#4a2a30", 0.55)
    # ciudad dañada: torres inclinadas y rotas
    for x, w, h, tilt in [(70, 90, 250, -18), (190, 70, 180, 8), (330, 110, 300, 14), (520, 80, 160, -6),
                          (720, 100, 270, -22), (900, 75, 200, 10), (1060, 120, 320, 16)]:
        s.poly([(x, 590), (x + tilt, 590 - h), (x + tilt + w * 0.35, 590 - h + 34), (x + tilt + w * 0.6, 590 - h - 12),
                (x + tilt + w, 590 - h + 26), (x + w, 590)], "#2c1b22")
        for row in range(3):
            for col in range(3):
                if s.rng.random() < 0.4:
                    s.rect(x + tilt * (0.6 - row * 0.2) + 12 + col * (w - 30) / 3, 590 - h + 60 + row * 44, 10, 16, "#ffb765", 0.8)
    s.ridge(590, 60, 90, "#1c1014")
    s.rect(0, 590, W, 130, "#4a2f22")
    s.motes(70, "#d9a47a", 300, 590, 1, 2.6)


def isla_oceano(s):
    s.sky("#1f7fd1", "#73c3ee", "#d8f3ff")
    s.orb(1030, 130, 52, "#fff6c8", "#ffe27a")
    for x, y, sc in [(180, 110, 1.3), (520, 180, 1.0), (820, 90, 0.8), (1150, 270, 1.1)]:
        s.cloud(x, y, sc, "#ffffff", 0.85)
    s.rect(0, 455, W, 265, s.grad([(0, "#3a9fcc", 1), (1, "#0a3c66", 1)]))
    for _ in range(90):
        x, y = s.rng.uniform(0, W), s.rng.uniform(465, 700)
        s.line(x, y, x + s.rng.uniform(14, 44), y, "#dff6ff", 2, 0.45)
    # islotes lejanos
    s.ellipse(140, 458, 90, 16, "#3f7a63")
    s.ellipse(1180, 460, 70, 12, "#3f7a63")
    # palmeras que sostienen las pasarelas
    for x, lean in [(385, -26), (895, 26)]:
        s.path(f"M{x + lean} 562 Q{x} 500 {x} 428", "none", 1, "#8a5a32", 20)
        for dx, dy in [(-105, 26), (-70, -30), (0, -52), (70, -30), (105, 26)]:
            s.path(f"M{x} 424 Q{x + dx * 0.6:.0f} {424 + dy - 26} {x + dx} {424 + dy}", "none", 1, "#2f8f4e", 14)


BACKGROUNDS = [falla_sismica, isla_oceano, arena, bosque, volcan, hielo, vacio, pozo, tormenta, atardecer, plataformas,
               distrito_plataformas, estacion_espacial, fabrica_lava, templo_ruinas,
               trampa_mortal, laboratorio_cinetico, puente_aereo, isla_flotante,
               azoteas_neon, dojo_cerezos, dunas_coloso, fondo_abisal, glaciar_roto,
               torre_reloj, tren_expreso, coliseo_dorado, islas_cielo,
               ring_boxeo, luna]


# ======================================================================
# Mapas nuevos (geometría y reglas)
# ======================================================================
def theme(preset, ground, line, floor):
    return {"preset": preset, "ground": ground, "line": line, "floor": floor, "mountains": False, "moon": False}


def plat(x, y, w, color, top, **extra):
    return {"x": x, "y": y, "w": w, "thickness": 18, "color": color, "top_color": top, **extra}


def seg(x, y, w, color, top):
    return {"x": x, "y": y, "w": w, "thickness": 22, "color": color, "top_color": top}


def crater(x, y, rx, ry):
    def oval(kx, ky, dy, color):
        pts = [[round(x + rx * kx * math.cos(i * math.pi / 9)), round(y + dy + ry * ky * math.sin(i * math.pi / 9))] for i in range(18)]
        return {"shape": "polygon", "layer": "front", "points": pts, "color": color}
    return [oval(1, 1, 0, "#989ca8"), oval(0.74, 0.62, 2, "#5b5f6c")]


NEW_STAGES = [
    {"id": "falla_sismica", "name": "Falla Sísmica", "description": "El terremoto parte el suelo en dos cuando menos lo esperas. Caer es KO.",
     "theme": theme("sunset", "#6b4630", "#e6b27a", "tiles"), "scene": "quake", "custom_ground": True, "walls": True,
     "bounds": {"left": 90, "right": 1190}, "fall_y": 735,
     "ground_segments": [seg(70, 590, 1140, "#6b4630", "#e6b27a")],
     "platforms": [plat(200, 445, 170, "#5a4038", "#e6b27a"), plat(910, 445, 170, "#5a4038", "#e6b27a")]},
    {"id": "isla_oceano", "name": "Isla en el Océano", "description": "Caer al agua es perder. Cuidado con las marejadas y los tsunamis.",
     "theme": theme("storm", "#e9cf8f", "#fff0bd", "sand"), "scene": "ocean", "custom_ground": True,
     "bounds": {"left": 230, "right": 1050}, "fall_y": 665,
     "ground_segments": [seg(220, 560, 840, "#e9cf8f", "#fff0bd")],
     "platforms": [plat(300, 420, 170, "#8a5a32", "#d9a566"), plat(810, 420, 170, "#8a5a32", "#d9a566")]},
    {"id": "luna", "name": "Superficie Lunar", "description": "Pelea en la Luna con la Tierra de fondo. Gravedad muy baja.",
     "theme": theme("void", "#7b7f8c", "#c9ccd6", "sand"), "gravity": 0.55,
     "platforms": [plat(220, 420, 180, "#686c79", "#d5d8e2"), plat(880, 420, 180, "#686c79", "#d5d8e2")],
     "decorations": crater(190, 650, 85, 18) + crater(470, 692, 60, 13) + crater(700, 640, 46, 10)
                    + crater(930, 680, 100, 21) + crater(1190, 635, 52, 11)},
    {"id": "ring_boxeo", "name": "Ring de Boxeo", "description": "Cuadrilátero con público que reacciona: sin plataformas ni trampas, solo puños.",
     "scene": "crowd",
     "theme": theme("night", "#b9c6dc", "#d8323c", "lines"), "bounds": {"left": 150, "right": 1130}},
    {"id": "azoteas_neon", "name": "Azoteas Neón", "description": "Lluvia, neones y tres cornisas. Terreno ideal para combos aéreos.",
     "theme": theme("void", "#191034", "#ff4fd8", "neon"),
     "platforms": [plat(150, 500, 230, "#2a1a55", "#3df5ff"), plat(525, 415, 230, "#2a1a55", "#ff4fd8"), plat(900, 500, 230, "#2a1a55", "#3df5ff")]},
    {"id": "dojo_cerezos", "name": "Dojo de Cerezos", "description": "Duelo limpio: suelo amplio, dos vigas bajas y ningún peligro.",
     "theme": theme("sunset", "#4a2a35", "#ffb0cb", "wood"),
     "platforms": [plat(220, 490, 190, "#5b2f34", "#ffcf9a"), plat(870, 490, 190, "#5b2f34", "#ffcf9a")]},
    {"id": "dunas_coloso", "name": "Dunas del Coloso", "description": "Arenas movedizas en el centro: frenan y desgastan a quien las pisa.",
     "theme": theme("sunset", "#a86c3c", "#ffe0a0", "sand"), "friction": 0.78,
     "platforms": [plat(130, 480, 200, "#8d6a55", "#e8cfa0"), plat(950, 480, 200, "#8d6a55", "#e8cfa0")],
     "hazards": [{"kind": "status", "x": 545, "w": 190, "height": 30, "every": 20, "color": "#8a5a2a",
                  "effects": [{"type": "slow", "duration": 40, "strength": 0.4}]},
                 {"kind": "damage", "x": 545, "w": 190, "height": 30, "every": 60, "amount": 3, "damage_type": "physical", "color": "#8a5a2a"}]},
    {"id": "fondo_abisal", "name": "Fondo Abisal", "description": "Bajo el mar: gravedad baja, saltos largos y una fuente que cura.",
     "theme": theme("storm", "#0b2a44", "#4fe0d0", "hex"), "gravity": 0.62, "friction": 0.86,
     "platforms": [plat(150, 450, 200, "#14506a", "#7df5e0"), plat(540, 340, 200, "#14506a", "#7df5e0", motion_y=45, motion_speed=0.02), plat(930, 450, 200, "#14506a", "#7df5e0")],
     "hazards": [{"kind": "heal", "x": 600, "w": 80, "every": 60, "amount": 4, "color": "#7dffb0", "period": 600, "on": 180}]},
    {"id": "glaciar_roto", "name": "Glaciar Roto", "description": "Dos témpanos resbaladizos y una grieta. Un témpano móvil la cruza.",
     "theme": theme("storm", "#9fd0ea", "#f2fbff", "ice"), "friction": 0.93, "custom_ground": True, "bounds": {"left": 150, "right": 1130},
     "ground_segments": [seg(150, 580, 420, "#8fc8e6", "#ffffff"), seg(710, 580, 420, "#8fc8e6", "#ffffff")],
     "platforms": [plat(555, 480, 170, "#6fb0d8", "#ffffff", motion_x=150, motion_speed=0.018)]},
    {"id": "torre_reloj", "name": "Torre del Reloj", "description": "Engranajes en movimiento: dos ascensores y un péndulo en lo alto.",
     "theme": theme("sunset", "#3a2620", "#e9b566", "metal"),
     "platforms": [plat(130, 450, 180, "#6b4930", "#f2c57a", motion_y=60, motion_speed=0.022),
                   plat(970, 450, 180, "#6b4930", "#f2c57a", motion_y=60, motion_speed=0.022, motion_phase=3.14),
                   plat(530, 370, 220, "#6b4930", "#f2c57a", motion_x=170, motion_speed=0.02)]},
    {"id": "tren_expreso", "name": "Tren Expreso", "description": "Tres vagones en marcha. Caer entre ellos es KO.",
     "theme": theme("sunset", "#7a2f3d", "#ffd98a", "metal"), "custom_ground": True, "bounds": {"left": 100, "right": 1180},
     "ground_segments": [seg(100, 590, 300, "#8d3848", "#ffd98a"), seg(490, 590, 300, "#8d3848", "#ffd98a"), seg(880, 590, 300, "#8d3848", "#ffd98a")],
     "platforms": [plat(280, 475, 160, "#4a3b63", "#ffc58a"), plat(840, 475, 160, "#4a3b63", "#ffc58a")]},
    {"id": "coliseo_dorado", "name": "Coliseo Dorado", "description": "Arena abierta sin plataformas ni trampas: solo cuenta tu técnica.",
     "theme": theme("sunset", "#c99355", "#fff0b8", "sand")},
    {"id": "islas_cielo", "name": "Islas del Cielo", "description": "Tres islas a distintas alturas entre las nubes. No caigas.",
     "theme": theme("forest", "#5f9f7a", "#d8ffd0", "tiles"), "custom_ground": True, "gravity": 0.9, "bounds": {"left": 120, "right": 1160},
     "ground_segments": [seg(120, 560, 300, "#5a4675", "#a8f0c0"), seg(500, 600, 280, "#5a4675", "#a8f0c0"), seg(860, 560, 300, "#5a4675", "#a8f0c0")],
     "platforms": [plat(350, 450, 170, "#80679f", "#ffd8f0", motion_y=30, motion_speed=0.025), plat(760, 450, 170, "#80679f", "#ffd8f0", motion_y=30, motion_speed=0.025, motion_phase=3.14)]},
]


# Distribuciones corregidas de mapas antiguos.
LAYOUTS = {
    # Plataformas claramente por encima del puente (antes quedaban a 65 px).
    "puente_aereo": [plat(230, 465, 170, "#68482f", "#d9b477"),
                     plat(540, 385, 200, "#68482f", "#e8c58a", motion_y=28, motion_speed=0.022),
                     plat(880, 465, 170, "#68482f", "#d9b477")],
    "fabrica_lava": [plat(130, 495, 230, "#38201d", "#ff7a32"),
                     plat(500, 400, 280, "#38201d", "#ff7a32"),
                     plat(920, 495, 230, "#38201d", "#ff7a32")],
    "trampa_mortal": [plat(110, 485, 200, "#332535", "#e5b5c5"),
                      plat(470, 410, 340, "#332535", "#e5b5c5"),
                      plat(970, 485, 200, "#332535", "#e5b5c5")],
}
LAYOUT_DESCRIPTIONS = {
    "trampa_mortal": "Sierras y pinchos a los lados: busca refugio en las pasarelas.",
}


# Clima (solo visual) y viento (empuja a los luchadores) de cada mapa.
def climate(kind, intensity=1.0, force=0.0, period=0, alternate=False):
    out = {"weather": {"type": kind, "intensity": intensity}}
    if force:
        out["wind"] = {"force": force, "period": period, "alternate": alternate}
    return out


CLIMATES = {
    "tormenta": climate("storm", 1.0, 1.6, 420, True),
    "azoteas_neon": climate("rain"),
    "hielo": climate("snow"),
    "glaciar_roto": climate("snow", 1.4, 0.9, 600, True),
    "dunas_coloso": climate("sand", 1.0, 1.4, 480),
    "dojo_cerezos": climate("petals"),
    "bosque": climate("leaves"),
    "volcan": {**climate("embers"), "scene": "volcano",
               "description": "Lava en el suelo y un volcán que entra en erupción: ¡cuidado con las rocas!"},
    "puente_aereo": climate("fog", 0.8, 0.8, 540, True),
}


def main():
    ART.mkdir(parents=True, exist_ok=True)
    for fn in BACKGROUNDS:
        s = Svg(fn.__name__)
        fn(s)
        s.save(fn.__name__)

    for stage in NEW_STAGES:
        data = {"bounds": {"left": 70, "right": 1210}, "gravity": 1, "friction": 0.82, **stage,
                **CLIMATES.get(stage["id"], {}),
                "background": f"res://assets/stages/{stage['id']}.svg"}
        (STAGES / f"{stage['id']}.json").write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")

    # Mapas anteriores: conservan sus reglas; solo se les asigna el fondo nuevo.
    new_ids = {s["id"] for s in NEW_STAGES}
    for fn in BACKGROUNDS:
        if fn.__name__ in new_ids:
            continue
        path = STAGES / f"{fn.__name__}.json"
        data = json.loads(path.read_text())
        url = f"res://assets/stages/{fn.__name__}.svg"
        th = data.setdefault("theme", {})
        data["background"] = url
        th["moon"] = False
        th["mountains"] = False
        data.pop("decorations", None)  # quedan integradas en el fondo
        if data["id"] in LAYOUTS:
            data["platforms"] = LAYOUTS[data["id"]]
            data["description"] = LAYOUT_DESCRIPTIONS.get(data["id"], data["description"])
        data.update(CLIMATES.get(data["id"], {}))
        path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    main()
