#!/usr/bin/env python3
"""Retratos (busto) propios para los personajes prefab: Filo, Ingeniero, Cronos, Titán,
Sellador, Metamorfo y Operador. Arcano y Palito tienen los suyos y no se tocan.
Uso: python3 tools/gen_portraits.py   (requiere Pillow)"""
import math
import os
import sys
import json

from PIL import Image, ImageChops, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
N = 512
SS = 3
W = N * SS


def rgb(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def shade(c, k):
    return tuple(max(0, min(255, int(v * k))) for v in c[:3]) + (255,)


def P(pts):
    return [(x * SS, y * SS) for x, y in pts]


class Canvas:
    def __init__(self, bg_top, bg_bot, glow):
        img = Image.new("RGBA", (W, W))
        px = img.load()
        t0, b0 = rgb(bg_top), rgb(bg_bot)
        for y in range(W):
            k = y / (W - 1)
            row = tuple(int(t0[i] + (b0[i] - t0[i]) * k) for i in range(3)) + (255,)
            for x in range(W):
                px[x, y] = row
        self.img = img
        self.glow(256, 210, 250, glow, 110)

    def layer(self):
        return Image.new("RGBA", (W, W), (0, 0, 0, 0))

    def glow(self, cx, cy, r, col, alpha):
        g = self.layer()
        d = ImageDraw.Draw(g)
        c = rgb(col)
        d.ellipse([(cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS], fill=c[:3] + (alpha,))
        g = g.filter(ImageFilter.GaussianBlur(r * SS * 0.45))
        self.img = Image.alpha_composite(self.img, g)

    def draw(self):
        self._l = self.layer()
        return ImageDraw.Draw(self._l)

    def commit(self, blur=0):
        l = self._l
        if blur:
            l = l.filter(ImageFilter.GaussianBlur(blur * SS))
        self.img = Image.alpha_composite(self.img, l)

    def save(self, path, frame):
        d = ImageDraw.Draw(self.img)
        c = rgb(frame)
        d.rectangle([0, 0, W - 1, W - 1], outline=c, width=10 * SS)
        # viñeta
        v = self.layer()
        vd = ImageDraw.Draw(v)
        vd.rectangle([0, 0, W, W], fill=(0, 0, 0, 0))
        out = self.img.resize((N, N), Image.LANCZOS).convert("RGB")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        out.save(path)


def poly(d, pts, fill, outline=None, w=3):
    d.polygon(P(pts), fill=fill)
    if outline:
        d.line(P(pts + [pts[0]]), fill=outline, width=w * SS, joint="curve")


def ell(d, box, fill, outline=None, w=3):
    d.ellipse([v * SS for v in box], fill=fill, outline=outline, width=w * SS if outline else 0)


def rrect(d, box, r, fill, outline=None, w=3):
    d.rounded_rectangle([v * SS for v in box], radius=r * SS, fill=fill, outline=outline, width=w * SS if outline else 0)


def line(d, a, b, w, col):
    d.line(P([a, b]), fill=col, width=int(w * SS))


INK = rgb("#14161f")


def head(d, cx, cy, skin, r=62, eyes=True, eye_col="#1b1b24"):
    ell(d, (cx - r, cy - r * 1.1, cx + r, cy + r * 1.05), skin, INK, 4)
    if eyes:
        for s in (-1, 1):
            ell(d, (cx + s * 24 - 8, cy - 8, cx + s * 24 + 8, cy + 10), rgb(eye_col))
            ell(d, (cx + s * 24 - 3, cy - 5, cx + s * 24 + 1, cy - 1), rgb("#ffffff"))


def torso(d, cx, top, w, bot, col, outline=INK):
    poly(d, [(cx - w, bot), (cx - w * 0.8, top + 25), (cx - w * 0.35, top), (cx + w * 0.35, top), (cx + w * 0.8, top + 25), (cx + w, bot)], col, outline, 4)


# ------------------------------------------------------------------ personajes

def filo(path):
    c = Canvas("#5a2b24", "#241413", "#ff7a59")
    d = c.draw()
    # franjas de velocidad
    for i in range(7):
        y = 90 + i * 55
        line(d, (20 + i * 9, y), (190 + i * 14, y - 24), 5, rgb("#ff9a7a", 70))
    c.commit()
    d = c.draw()
    skin = rgb("#f2c09c")
    # espada tras el hombro
    poly(d, [(392, 40), (410, 52), (250, 300), (232, 288)], rgb("#dfe6f2"), INK, 4)
    poly(d, [(392, 40), (410, 52), (340, 150), (330, 140)], rgb("#ffffff"))
    line(d, (222, 292), (262, 318), 14, rgb("#6b2a1e"))
    line(d, (232, 280), (270, 330), 8, INK)
    # cuerpo
    torso(d, 256, 330, 190, 512, rgb("#ffffff"))
    poly(d, [(256, 336), (186, 512), (326, 512)], rgb("#c9544a"), INK, 3)   # kimono rojo
    poly(d, [(256, 336), (232, 420), (256, 512), (280, 420)], rgb("#2a1c1c"))
    # bufanda
    poly(d, [(170, 330), (342, 330), (360, 372), (256, 396), (152, 372)], rgb("#ff7a59"), INK, 4)
    poly(d, [(330, 360), (420, 400), (400, 470), (330, 400)], rgb("#e45a3c"), INK, 4)
    # cabeza
    head(d, 256, 245, skin)
    # pelo y cinta
    poly(d, [(188, 215), (210, 150), (260, 128), (318, 150), (330, 215), (300, 190), (262, 200), (225, 188)], rgb("#2b1f1c"), INK, 4)
    poly(d, [(205, 205), (190, 130), (222, 150)], rgb("#2b1f1c"), INK, 3)
    rrect(d, (190, 200, 322, 226), 6, rgb("#ffffff"), INK, 3)
    poly(d, [(322, 206), (392, 226), (384, 250), (322, 222)], rgb("#ffffff"), INK, 3)
    # cejas decididas
    line(d, (214, 232), (244, 240), 6, INK)
    line(d, (298, 232), (268, 240), 6, INK)
    # sonrisa
    d.arc(P([(236, 268), (276, 296)]), 20, 160, fill=INK, width=4 * SS)
    c.commit()
    c.save(path, "#ff7a59")


def ingeniero(path):
    c = Canvas("#4b3b1a", "#1d1710", "#ffc857")
    d = c.draw()
    # engranajes de fondo
    for cx, cy, r in ((90, 120, 70), (430, 90, 48), (410, 300, 40)):
        for k in range(10):
            a = k / 10 * math.tau
            x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
            ell(d, (x - 10, y - 10, x + 10, y + 10), rgb("#ffc857", 60))
        ell(d, (cx - r * 0.82, cy - r * 0.82, cx + r * 0.82, cy + r * 0.82), rgb("#ffc857", 60))
        ell(d, (cx - r * 0.35, cy - r * 0.35, cx + r * 0.35, cy + r * 0.35), rgb("#1d1710", 255))
    c.commit()
    d = c.draw()
    skin = rgb("#e8b48a")
    # mochila
    rrect(d, (80, 330, 200, 512), 20, rgb("#6f6f78"), INK, 4)
    line(d, (110, 330), (110, 290), 10, rgb("#c0c0c8"))
    ell(d, (96, 276, 126, 304), rgb("#ff5a4a"), INK, 3)
    # torso: mono naranja
    torso(d, 256, 336, 185, 512, rgb("#e08a2e"))
    rrect(d, (196, 380, 316, 450), 10, rgb("#c47320"), INK, 3)
    for x in (214, 256, 298):
        ell(d, (x - 7, 398, x + 7, 412), rgb("#2b2b33"), INK, 2)
    line(d, (160, 360), (210, 340), 12, rgb("#5a5a64"))
    line(d, (352, 360), (302, 340), 12, rgb("#5a5a64"))
    # llave inglesa
    line(d, (380, 470), (440, 380), 16, rgb("#d9d9e2"))
    poly(d, [(426, 360), (462, 372), (450, 404), (430, 396), (418, 384)], rgb("#d9d9e2"), INK, 4)
    head(d, 256, 250, skin, eyes=False)
    # casco y gafas
    poly(d, [(184, 232), (194, 160), (256, 128), (318, 160), (328, 232), (256, 214)], rgb("#ffc857"), INK, 4)
    rrect(d, (200, 196, 312, 246), 18, rgb("#2b2b33"), INK, 4)
    for s in (-1, 1):
        ell(d, (256 + s * 30 - 24, 200, 256 + s * 30 + 24, 244), rgb("#8fe9ff"), INK, 4)
        ell(d, (256 + s * 30 - 12, 208, 256 + s * 30 - 2, 218), rgb("#ffffff"))
    ell(d, (236, 130, 276, 158), rgb("#fff3b0"), INK, 3)
    # bigote
    poly(d, [(226, 282), (256, 272), (286, 282), (268, 296), (256, 290), (244, 296)], rgb("#5a3a22"), INK, 3)
    c.commit()
    c.save(path, "#ffc857")


def cronos(path):
    c = Canvas("#2b1f4a", "#120d22", "#c9a0ff")
    d = c.draw()
    # esfera de reloj gigante
    cx, cy, R = 256, 230, 215
    ell(d, (cx - R, cy - R, cx + R, cy + R), rgb("#c9a0ff", 28), rgb("#c9a0ff", 140), 5)
    ell(d, (cx - R + 28, cy - R + 28, cx + R - 28, cy + R - 28), (0, 0, 0, 0), rgb("#c9a0ff", 90), 3)
    for k in range(12):
        a = k / 12 * math.tau - math.pi / 2
        r1, r2 = R - 8, R - (44 if k % 3 == 0 else 28)
        line(d, (cx + math.cos(a) * r1, cy + math.sin(a) * r1), (cx + math.cos(a) * r2, cy + math.sin(a) * r2), 7 if k % 3 == 0 else 4, rgb("#e5ccff", 190))
    line(d, (cx, cy), (cx + 110, cy - 90), 8, rgb("#e5ccff", 190))
    line(d, (cx, cy), (cx - 40, cy - 150), 6, rgb("#e5ccff", 190))
    c.commit()
    d = c.draw()
    # capa con capucha
    poly(d, [(256, 120), (350, 170), (372, 290), (470, 512), (42, 512), (140, 290), (162, 170)], rgb("#25193f"), INK, 5)
    poly(d, [(256, 150), (326, 190), (336, 290), (256, 330), (176, 290), (186, 190)], rgb("#0f0a1e"), INK, 4)
    # borde dorado
    line(d, (140, 290), (42, 512), 6, rgb("#e0b95a"))
    line(d, (372, 290), (470, 512), 6, rgb("#e0b95a"))
    # rostro en sombra con ojos
    for s in (-1, 1):
        poly(d, [(256 + s * 22, 236), (256 + s * 58, 228), (256 + s * 54, 244), (256 + s * 28, 248)], rgb("#e8d4ff"))
        ell(d, (256 + s * 40 - 4, 232, 256 + s * 40 + 4, 242), rgb("#7a3df0"))
    # reloj de arena en el pecho
    poly(d, [(222, 390), (290, 390), (262, 430), (290, 470), (222, 470), (250, 430)], rgb("#e0b95a", 60), rgb("#e0b95a"), 4)
    poly(d, [(236, 396), (276, 396), (256, 424)], rgb("#e8d4ff"))
    poly(d, [(238, 466), (274, 466), (256, 444)], rgb("#e8d4ff"))
    # manos con energía
    for s in (-1, 1):
        ell(d, (256 + s * 150 - 26, 400, 256 + s * 150 + 26, 452), rgb("#e8d4ff"), INK, 4)
        ell(d, (256 + s * 150 - 46, 384, 256 + s * 150 + 46, 468), rgb("#c9a0ff", 60))
    c.commit()
    c.save(path, "#c9a0ff")


def titan(path):
    c = Canvas("#233a63", "#0c1424", "#7fb2ff")
    d = c.draw()
    for i in range(6):
        x = 30 + i * 95
        poly(d, [(x, 512), (x + 40, 120 + (i % 3) * 40), (x + 80, 512)], rgb("#7fb2ff", 26))
    c.commit()
    d = c.draw()
    steel, dark = rgb("#8ea6c8"), rgb("#4a5c7e")
    # hombreras gigantes
    for s in (-1, 1):
        poly(d, [(256 + s * 70, 340), (256 + s * 150, 318), (256 + s * 246, 360), (256 + s * 232, 440), (256 + s * 120, 420)], steel, INK, 5)
        for k in range(3):
            line(d, (256 + s * (150 + k * 24), 330 + k * 12), (256 + s * (140 + k * 26), 420 + k * 6), 5, dark)
        poly(d, [(256 + s * 200, 322), (256 + s * 232, 290), (256 + s * 246, 360)], rgb("#c9d8ee"), INK, 4)   # pincho
    # pechera
    torso(d, 256, 340, 120, 512, rgb("#5f7399"))
    ell(d, (220, 392, 292, 464), rgb("#7fb2ff"), INK, 5)
    ell(d, (236, 408, 276, 448), rgb("#e6f1ff"))
    # casco
    poly(d, [(176, 270), (182, 170), (256, 126), (330, 170), (336, 270), (312, 318), (200, 318)], steel, INK, 5)
    poly(d, [(176, 190), (118, 120), (150, 214)], rgb("#c9d8ee"), INK, 4)   # cuernos
    poly(d, [(336, 190), (394, 120), (362, 214)], rgb("#c9d8ee"), INK, 4)
    poly(d, [(256, 126), (240, 100), (256, 60), (272, 100)], rgb("#7fb2ff"), INK, 4)   # cresta
    # visera
    poly(d, [(196, 230), (316, 230), (310, 262), (200, 262)], rgb("#0a1020"), INK, 4)
    for s in (-1, 1):
        poly(d, [(256 + s * 26, 238), (256 + s * 70, 238), (256 + s * 66, 254), (256 + s * 30, 254)], rgb("#7fe3ff"))
    for y in (282, 296, 310):
        line(d, (226, y), (286, y), 4, dark)
    c.commit()
    c.save(path, "#7fb2ff")


def sellador(path):
    c = Canvas("#3b1d5c", "#140a22", "#c58bff")
    d = c.draw()
    # círculo de sello rúnico
    cx, cy = 256, 235
    for R, wd in ((225, 4), (195, 3)):
        ell(d, (cx - R, cy - R, cx + R, cy + R), (0, 0, 0, 0), rgb("#c58bff", 150), wd)
    for k in range(8):
        a = k / 8 * math.tau
        x, y = cx + math.cos(a) * 210, cy + math.sin(a) * 210
        poly(d, [(x, y - 16), (x + 12, y), (x, y + 16), (x - 12, y)], rgb("#e6c8ff", 190))
    star = [(cx + math.cos(k * 4 * math.pi / 5 - math.pi / 2) * 195, cy + math.sin(k * 4 * math.pi / 5 - math.pi / 2) * 195) for k in range(5)]
    d.line(P(star + [star[0]]), fill=rgb("#c58bff", 110), width=3 * SS)
    c.commit()
    d = c.draw()
    # túnica
    poly(d, [(256, 128), (340, 168), (366, 300), (450, 512), (62, 512), (146, 300), (172, 168)], rgb("#3a2160"), INK, 5)
    poly(d, [(256, 160), (322, 196), (330, 288), (256, 318), (182, 288), (190, 196)], rgb("#0e0818"), INK, 4)
    # estola con runas
    poly(d, [(206, 330), (256, 350), (306, 330), (320, 512), (192, 512)], rgb("#c58bff"), INK, 4)
    for y, sym in ((380, 0), (420, 1), (460, 2)):
        if sym == 0:
            line(d, (256, y - 12), (256, y + 12), 5, rgb("#2a1646"))
            line(d, (244, y), (268, y), 5, rgb("#2a1646"))
        elif sym == 1:
            ell(d, (244, y - 12, 268, y + 12), (0, 0, 0, 0), rgb("#2a1646"), 5)
        else:
            poly(d, [(256, y - 14), (270, y + 12), (242, y + 12)], (0, 0, 0, 0), rgb("#2a1646"), 4)
    # máscara blanca y ojos
    poly(d, [(206, 210), (306, 210), (300, 270), (256, 300), (212, 270)], rgb("#efe6ff"), INK, 4)
    for s in (-1, 1):
        poly(d, [(256 + s * 18, 232), (256 + s * 52, 224), (256 + s * 46, 246), (256 + s * 22, 248)], rgb("#7a3df0"), INK, 3)
    line(d, (256, 250), (256, 286), 4, rgb("#7a3df0"))
    ell(d, (244, 192, 268, 216), rgb("#c58bff"), INK, 3)   # sello en la frente
    # mano con sello
    ell(d, (352, 396, 412, 456), rgb("#efe6ff"), INK, 4)
    ell(d, (332, 380, 432, 476), rgb("#c58bff", 70))
    c.commit()
    c.save(path, "#c58bff")


def metamorfo(path):
    c = Canvas("#12403a", "#08201d", "#56d6b2")
    d = c.draw()
    # cuatro orbes elementales
    for (x, y), col in (((90, 110), "#ff7048"), ((430, 110), "#65cfff"), ((90, 360), "#a47aff"), ((430, 360), "#56d6b2")):
        ell(d, (x - 40, y - 40, x + 40, y + 40), rgb(col, 70))
        ell(d, (x - 22, y - 22, x + 22, y + 22), rgb(col, 230), INK, 3)
        ell(d, (x - 12, y - 14, x - 2, y - 4), rgb("#ffffff", 220))
    c.commit()
    d = c.draw()
    body = rgb("#56d6b2")
    # cuerpo amorfo
    poly(d, [(256, 118), (330, 150), (364, 240), (420, 330), (452, 512), (60, 512), (92, 330), (148, 240), (182, 150)], body, INK, 5)
    poly(d, [(256, 150), (300, 176), (322, 250), (368, 340), (396, 512), (256, 512)], shade(body, 0.82))
    # gotas y tentáculos
    for x, y, r in ((120, 300, 24), (400, 280, 20), (150, 420, 16), (372, 440, 18)):
        ell(d, (x - r, y - r, x + r, y + r), body, INK, 4)
    # núcleo
    ell(d, (216, 360, 296, 440), rgb("#d8fff1"), INK, 5)
    ell(d, (232, 376, 280, 424), rgb("#56d6b2"))
    ell(d, (244, 388, 262, 406), rgb("#ffffff"))
    # cabeza y ojos brillantes
    ell(d, (190, 150, 322, 290), shade(body, 1.1), INK, 5)
    for s in (-1, 1):
        poly(d, [(256 + s * 20, 214), (256 + s * 64, 200), (256 + s * 58, 238), (256 + s * 24, 240)], rgb("#eafff7"), INK, 3)
        ell(d, (256 + s * 40 - 7, 214, 256 + s * 40 + 7, 232), rgb("#0b3b33"))
    # cuernos de energía
    poly(d, [(206, 168), (176, 100), (236, 150)], rgb("#d8fff1"), INK, 3)
    poly(d, [(306, 168), (336, 100), (276, 150)], rgb("#d8fff1"), INK, 3)
    c.commit()
    c.save(path, "#56d6b2")


def operador(path):
    c = Canvas("#3c3a24", "#16160d", "#b7a66a")
    d = c.draw()
    # mira telescópica de fondo
    cx, cy = 256, 235
    ell(d, (cx - 220, cy - 220, cx + 220, cy + 220), (0, 0, 0, 0), rgb("#b7a66a", 100), 3)
    line(d, (cx - 235, cy), (cx + 235, cy), 2, rgb("#b7a66a", 90))
    line(d, (cx, cy - 235), (cx, cy + 235), 2, rgb("#b7a66a", 90))
    for k in range(-4, 5):
        line(d, (cx + k * 40, cy - 8), (cx + k * 40, cy + 8), 2, rgb("#b7a66a", 90))
    c.commit()
    d = c.draw()
    skin = rgb("#d9a77e")
    # rifle cruzado
    poly(d, [(60, 470), (80, 440), (400, 360), (420, 384)], rgb("#2c2d33"), INK, 4)
    rrect(d, (330, 340, 450, 384), 8, rgb("#3a3b44"), INK, 4)
    line(d, (440, 362), (500, 350), 10, rgb("#1e1f25"))
    # chaleco
    torso(d, 256, 340, 190, 512, rgb("#5d6140"))
    poly(d, [(190, 345), (322, 345), (336, 512), (176, 512)], rgb("#7a7d58"), INK, 4)
    for x in (206, 256, 306):
        rrect(d, (x - 24, 400, x + 24, 460), 6, rgb("#4a4d32"), INK, 3)
    ell(d, (240, 358, 272, 380), rgb("#d6c98a"), INK, 3)
    # cuello y cabeza
    rrect(d, (226, 300, 286, 350), 10, skin, INK, 4)
    head(d, 256, 250, skin, r=58, eyes=False)
    # casco táctico y gafas
    poly(d, [(190, 232), (192, 160), (256, 124), (320, 160), (322, 232), (294, 214), (218, 214)], rgb("#6c704c"), INK, 5)
    rrect(d, (186, 214, 326, 232), 6, rgb("#4a4d32"), INK, 3)
    rrect(d, (204, 220, 308, 258), 14, rgb("#16181c"), INK, 4)
    for s in (-1, 1):
        rrect(d, (256 + s * 28 - 22, 226, 256 + s * 28 + 22, 252), 10, rgb("#ffb347"), INK, 3)
        ell(d, (256 + s * 28 - 14, 230, 256 + s * 28 - 4, 238), rgb("#fff0c2"))
    # mascarilla / barbilla
    poly(d, [(204, 270), (308, 270), (290, 312), (256, 320), (222, 312)], rgb("#3a3d28"), INK, 4)
    for x in (232, 256, 280):
        line(d, (x, 282), (x, 306), 3, rgb("#16181c"))
    # comunicador
    line(d, (322, 250), (350, 296), 6, INK)
    ell(d, (344, 290, 362, 308), rgb("#ff5a4a"), INK, 3)
    c.commit()
    c.save(path, "#b7a66a")


def claudius(path):
    c = Canvas("#5a2f20", "#1d100b", "#d97757")
    d = c.draw()
    # rayos de luz radiantes tras el héroe
    for k in range(16):
        a = k / 16 * math.tau
        poly(d, [(256, 235), (256 + math.cos(a - 0.07) * 380, 235 + math.sin(a - 0.07) * 380), (256 + math.cos(a + 0.07) * 380, 235 + math.sin(a + 0.07) * 380)], rgb("#ffd2b0", 34 if k % 2 else 18))
    c.commit()
    d = c.draw()
    skin = rgb("#e9b48d")
    bronze, cream, clay = rgb("#b9774a"), rgb("#f4ead8"), rgb("#d97757")
    # capa
    poly(d, [(120, 330), (180, 300), (180, 512), (60, 512)], rgb("#8f3a22"), INK, 4)
    poly(d, [(392, 330), (332, 300), (332, 512), (452, 512)], rgb("#8f3a22"), INK, 4)
    # escudo con la estrella (a la izquierda del retrato)
    rrect(d, (28, 270, 168, 512), 26, bronze, INK, 5)
    rrect(d, (44, 286, 152, 512), 20, cream, rgb("#8a5a3a"), 4)
    line(d, (98, 288), (98, 512), 4, rgb("#d9c4a0"))
    star = []
    for k in range(16):
        a = k / 16 * math.tau - math.pi / 2
        r = 38 if k % 2 == 0 else 14
        star.append((98 + math.cos(a) * r, 392 + math.sin(a) * r))
    poly(d, star, clay, INK, 3)
    # torso: coraza segmentada
    torso(d, 262, 332, 175, 512, bronze)
    for k in range(5):
        yy = 372 + k * 28
        rrect(d, (150 + k * 6, yy, 374 - k * 6, yy + 24), 8, cream if k % 2 == 0 else rgb("#e3d3b4"), INK, 3)
    star = []
    for k in range(16):
        a = k / 16 * math.tau - math.pi / 2
        r = 24 if k % 2 == 0 else 9
        star.append((262 + math.cos(a) * r, 420 + math.sin(a) * r))
    poly(d, star, clay, INK, 3)
    # hombreras
    poly(d, [(110, 350), (178, 322), (200, 372), (130, 396)], bronze, INK, 4)
    poly(d, [(414, 350), (346, 322), (324, 372), (394, 396)], bronze, INK, 4)
    # cuello y cabeza
    rrect(d, (232, 300, 292, 346), 10, skin, INK, 4)
    head(d, 262, 250, skin, r=60, eyes=False)
    # galea con carrilleras y cresta
    poly(d, [(196, 232), (196, 150), (262, 112), (328, 150), (328, 232), (312, 214), (212, 214)], rgb("#c9895a"), INK, 5)
    rrect(d, (190, 188, 334, 206), 7, rgb("#e0b88a"), INK, 3)
    poly(d, [(196, 214), (204, 300), (234, 280), (226, 214)], rgb("#c9895a"), INK, 4)
    poly(d, [(328, 214), (320, 300), (290, 280), (298, 214)], rgb("#c9895a"), INK, 4)
    plume = [(222, 132), (250, 66), (310, 40), (388, 62), (430, 118), (370, 98), (312, 100), (262, 124)]
    poly(d, plume, cream, INK, 5)
    for k in range(7):
        x0 = 262 + k * 24
        line(d, (x0, 118 - k * 6), (x0 + 16, 74 + k * 3), 3, rgb("#d9b98e"))
    poly(d, [(262, 116), (330, 100), (312, 128)], clay, INK, 3)
    # rostro sereno: cejas, ojos cálidos y media sonrisa
    line(d, (222, 232), (252, 226), 5, INK)
    line(d, (272, 226), (302, 232), 5, INK)
    for s in (-1, 1):
        ell(d, (262 + s * 28 - 9, 238, 262 + s * 28 + 9, 258), rgb("#1b1b24"))
        ell(d, (262 + s * 28 - 3, 242, 262 + s * 28 + 2, 247), rgb("#ffffff"))
    d.arc(P([(238, 266), (286, 300)]), 20, 160, fill=INK, width=5 * SS)
    # gladius al hombro
    poly(d, [(400, 230), (420, 236), (352, 392), (334, 384)], rgb("#eef2f7"), INK, 4)
    rrect(d, (322, 380, 366, 398), 6, rgb("#8f3a22"), INK, 3)
    c.commit()
    c.save(path, "#d97757")


BUILD = {
    "filo": (filo, "#ff7a59"), "ingeniero": (ingeniero, "#ffc857"), "cronos": (cronos, "#c9a0ff"),
    "titan": (titan, "#7fb2ff"), "sellador": (sellador, "#c58bff"), "metamorfo": (metamorfo, "#56d6b2"),
    "operador": (operador, "#b7a66a"), "claudius": (claudius, "#d97757"),
}

if __name__ == "__main__":
    only = sys.argv[1:] or list(BUILD)
    for cid in only:
        fn, _ = BUILD[cid]
        out = os.path.join(ROOT, "characters", cid, "assets", "portraits", "profile.png")
        if cid == "sellador":
            manifest_path = os.path.join(ROOT, "characters", cid, "manifest.json")
            if os.path.isfile(manifest_path):
                major = str(json.load(open(manifest_path, encoding="utf-8")).get("version", "")).split(".")[0]
                if major.isdigit() and int(major) >= 2:
                    if not os.path.isfile(out) or os.path.getsize(out) == 0:
                        raise FileNotFoundError("Sellador remaster no tiene su retrato aprobado")
                    print("Se conserva el retrato del Sellador integrado remasterizado.")
                    continue
        fn(out)
        print("ok", cid)
