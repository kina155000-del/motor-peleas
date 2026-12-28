#!/usr/bin/env python3
"""Verify all four high-density Android launcher layers in a built APK."""
from pathlib import Path
from io import BytesIO
import argparse
import zipfile
from PIL import Image, ImageChops, ImageStat


def rms(actual, expected):
    # Compare central intact graphics. Legacy exporters can discard alpha at
    # rounded corners; adaptive layers preserve exact opacity.
    a=actual.convert("RGBA"); e=expected.convert("RGBA")
    if a.size!=e.size:raise ValueError(f"Wrong launcher size {a.size}, expected {e.size}")
    def normalized(img):
        # Ignore invisible pixels' RGB values and compare their alpha channel.
        plate=Image.new("RGBA",img.size,(0,0,0,255));plate.alpha_composite(img)
        rgb=plate.convert("RGB")
        return rgb.resize((96,96),getattr(Image, "Resampling", Image).LANCZOS)
    stat=ImageStat.Stat(ImageChops.difference(normalized(a),normalized(e)))
    return max(stat.rms)


def verify(apk,root):
    paths={"icon.png":"icon_192.png","icon_foreground.png":"fg_432.png",
           "icon_background.png":"bg_432.png","icon_monochrome.png":"mono_432.png"}
    with zipfile.ZipFile(apk) as z:
        names=set(z.namelist())
        # Gradle release resource optimization may rename mipmap paths to
        # res/a7.png. Use exact-density, unique image matching in that case.
        used=set()
        for resource,source in paths.items():
            direct=[n for n in (f"res/mipmap-xxxhdpi-v4/{resource}",f"res/mipmap-xxxhdpi/{resource}") if n in names]
            matches=[]
            with Image.open(root/source) as expected:
                for entry in direct or sorted(n for n in names if n.startswith("res/") and n.lower().endswith((".png",".webp")) and n not in used):
                    try:
                        with Image.open(BytesIO(z.read(entry))) as actual:
                            if actual.size==expected.size:matches.append((rms(actual,expected),entry))
                    except OSError:
                        continue
            if not matches:
                raise ValueError(f"{apk}: missing launcher layer {resource}")
            error,entry=min(matches)
            if error>12: raise ValueError(f"{apk}: launcher {resource} differs ({error:.2f})")
            used.add(entry)
            print(f"APK ICON OK: {apk.name} {resource} -> {entry} ({error:.2f})")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("apk",type=Path,nargs="+")
    p.add_argument("--root",type=Path,default=Path(__file__).resolve().parents[1]/"assets/icon")
    a=p.parse_args()
    for apk in a.apk:verify(apk,a.root)
