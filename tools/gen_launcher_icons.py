#!/usr/bin/env python3
"""Render original Fight Clash crest into platform-safe PNG and multi-size ICO art."""
from pathlib import Path
from io import BytesIO
import struct
from PIL import Image, ImageDraw, ImageChops

ROOT = Path(__file__).resolve().parents[1]
SIZES = (16, 32, 48, 64, 128, 256)
GOLD = "#e5be65"
DARK = "#0b0a08"


def shield(n: int, badge: str = "") -> Image.Image:
    """Original polygon geometry from assets/ui/clash/clash_crest.svg."""
    # Render at high resolution then downsample in the callers.
    im = Image.new("RGBA", (n, n))
    d = ImageDraw.Draw(im)
    def points(seq):
        return [(round(x * n / 112), round(y * n / 112)) for x, y in seq]
    def poly(seq, fill):
        d.polygon(points(seq), fill=fill)
    def line(seq, fill, width):
        d.line(points(seq), fill=fill, width=max(1, round(width*n/112)), joint="curve")
    outer=[(56,3),(102,28),(102,83),(56,109),(10,83),(10,28)]
    inner=[(56,9),(96,32),(96,80),(56,103),(16,80),(16,32)]
    poly(outer,DARK); line(outer+[outer[0]],GOLD,2.8)
    poly(inner,"#24211a"); line(inner+[inner[0]],"#766447",1.4)
    poly([(23,25),(50,40),(44,49),(22,38)],"#ffdb86")
    poly([(89,25),(62,40),(68,49),(90,38)],"#e9e3d4")
    poly([(24,52),(55,52),(50,61),(36,61),(36,70),(49,70),(43,79),(36,79),(36,91),(24,84)],"#fffaf0")
    poly([(59,52),(88,52),(81,62),(69,62),(69,80),(79,77),(88,84),(62,94),(57,85)],"#e2d8bf")
    poly([(51,14),(61,14),(56,24)],"#ffd37f")
    poly([(49,101),(63,101),(56,106)],"#ffd37f")
    if badge:
        # Small individual symbol for each independent desktop tool.
        c=(88,86); r=19
        d.ellipse([*points([(c[0]-r,c[1]-r)])[0],*points([(c[0]+r,c[1]+r)])[0]],fill="#0b0a08",outline=GOLD,width=max(2,n//50))
        if badge=="character":
            line([(78,97),(81,86),(93,75),(99,81),(86,93),(78,97)],"#fdf2d7",3)
            line([(92,77),(97,82)],GOLD,2)
        elif badge=="audio":
            line([(75,87),(80,87),(83,77),(88,97),(92,80),(96,91),(101,91)],"#fdf2d7",3)
        else:
            line([(79,79),(87,88),(97,79),(96,96),(87,88),(78,96)],"#fdf2d7",2.3)
            for x,y in [(79,79),(97,79),(96,96),(78,96),(87,88)]:
                p1,p2=points([(x-2.4,y-2.4),(x+2.4,y+2.4)])
                d.ellipse([*p1,*p2],fill=GOLD)
    return im


def background(n: int) -> Image.Image:
    im=Image.new("RGBA",(n,n),"#131210")
    d=ImageDraw.Draw(im)
    # Static black/gold beveled plate, opaque adaptive background.
    w=n
    d.polygon([(0,0),(w*0.73,0),(0,w*0.73)],fill="#242018")
    d.polygon([(w,w),(w*0.38,w),(w,w*0.38)],fill="#1a1917")
    d.line([(0,w*0.34),(w*0.34,0)],fill="#3b3021",width=max(1,w//128))
    return im


def icon(n: int, badge: str = "") -> Image.Image:
    # Supersample into a rounded square, transparent outside for desktop.
    k = max(512, n*2)
    base = background(k)
    mask = Image.new("L",(k,k))
    md = ImageDraw.Draw(mask)
    md.rounded_rectangle((k*0.025,k*0.025,k*0.975,k*0.975),radius=k*0.18,fill=255)
    base.putalpha(mask)
    d=ImageDraw.Draw(base)
    d.rounded_rectangle((k*0.055,k*0.055,k*0.945,k*0.945),radius=k*0.15,outline="#806738",width=max(2,k//110))
    crest=shield(round(k*.81),badge)
    base.alpha_composite(crest,((k-crest.width)//2,(k-crest.height)//2))
    return base.resize((n,n),getattr(Image, "Resampling", Image).LANCZOS)


def dib(im: Image.Image) -> bytes:
    n=im.width
    pixels=im.tobytes("raw","BGRA",0,-1)
    stride=((n+31)//32)*4
    mask=bytearray()
    alpha=im.getchannel("A")
    for y in range(n-1,-1,-1):
        row=bytearray(stride)
        for x in range(n):
            if alpha.getpixel((x,y))==0:
                row[x//8]|=0x80>>(x%8)
        mask.extend(row)
    return struct.pack("<IiiHHIIiiII",40,n,n*2,1,32,0,len(pixels),0,0,0,0)+pixels+bytes(mask)


def ico(path: Path,badge: str = ""):
    payloads=[]
    for n in SIZES:
        im=icon(n,badge)
        if n==256:
            f=BytesIO();im.save(f,format="PNG",optimize=True);data=f.getvalue()
        else:
            data=dib(im)
        payloads.append((n,data))
    off=6+16*len(payloads);entries=[]
    for n,data in payloads:
        entries.append(struct.pack("<BBBBHHII",n%256,n%256,0,0,1,32,len(data),off))
        off+=len(data)
    path.write_bytes(struct.pack("<HHH",0,1,len(payloads))+b"".join(entries)+b"".join(data for _,data in payloads))


def main():
    dest=ROOT/"assets/icon"
    dest.mkdir(exist_ok=True,parents=True)
    icon(512).save(ROOT/"icon.png",optimize=True)
    icon(192).save(dest/"icon_192.png",optimize=True)
    background(432).save(dest/"bg_432.png",optimize=True)
    # Android adaptive masks guarantee only the central 66dp of the 108dp
    # canvas. A 248px crest fits inside that 264px diameter safe zone.
    fg=Image.new("RGBA",(432,432))
    crest=shield(248)
    fg.alpha_composite(crest,((432-248)//2,(432-248)//2))
    fg.save(dest/"fg_432.png",optimize=True)
    # Android themed icon: outline and FC glyphs, not a solid filled hexagon.
    light=fg.convert("L").point(lambda v:max(0,min(255,round((v-75)*255/90))))
    themed=Image.new("RGBA",(432,432),"white")
    themed.putalpha(ImageChops.multiply(light,fg.getchannel("A")))
    themed.save(dest/"mono_432.png",optimize=True)
    ico(dest/"game.ico")
    for folder,badge in [(ROOT/"tools/character_studio","character"),(ROOT/"tools/audio_studio","audio")]:
        icon(256,badge).save(folder/"icon.png",optimize=True)
        ico(folder/"icon.ico",badge)
    ico(dest/"ia.ico","ia")
    print("Fight Clash launcher artwork: legacy/adaptive, game, character, audio, IA.")


if __name__=="__main__":
    main()
