#!/usr/bin/env python3
"""Prepare the Godot 4.4.1 Gradle template for Android TV and Fire OS TV APKs."""
from __future__ import annotations

import argparse
import re
from pathlib import Path
import xml.etree.ElementTree as ET
from PIL import Image, ImageDraw, ImageFont

ANDROID = "http://schemas.android.com/apk/res/android"
TOOLS = "http://schemas.android.com/tools"
ET.register_namespace("android", ANDROID)
ET.register_namespace("tools", TOOLS)
A = "{%s}" % ANDROID


def patch_manifest(path: Path) -> None:
    tree = ET.parse(path)
    root = tree.getroot()
    application = root.find("application")
    if application is None:
        raise ValueError("Godot template does not contain an application")
    # Keep the launcher eligible on devices without a touchscreen.
    for name in ("android.hardware.touchscreen", "android.software.leanback",
                 "android.hardware.gamepad"):
        entry = root.find(f"uses-feature[@{A}name='{name}']")
        if entry is None:
            entry = ET.Element("uses-feature", {A + "name": name})
            root.insert(list(root).index(application), entry)
        entry.set(A + "required", "false")
    application.set(A + "banner", "@drawable/fightclash_tv_banner")
    main = application.find(f"activity[@{A}name='.GodotApp']")
    if main is None:
        raise ValueError("Godot template does not contain GodotApp")
    main.set(A + "banner", "@drawable/fightclash_tv_banner")
    launch = next((f for f in main.findall("intent-filter")
                   if f.find(f"action[@{A}name='android.intent.action.MAIN']") is not None), None)
    if launch is None:
        raise ValueError("Godot template does not contain the main launcher")
    name = "android.intent.category.LEANBACK_LAUNCHER"
    if launch.find(f"category[@{A}name='{name}']") is None:
        ET.SubElement(launch, "category", {A + "name": name})
    ET.indent(tree, space="    ")
    tree.write(path, encoding="utf-8", xml_declaration=True)


def patch_gradle(path: Path) -> None:
    """Do not deflate already-compressed character archives inside TV APKs."""
    text = path.read_text(encoding="utf-8")
    marker = 'noCompress "cha" // Fight Clash: direct random access'
    jet_marker = 'noCompress "jet" // Fight Clash: direct random access'
    if marker in text and jet_marker in text:
        return
    needed = [entry for entry in (marker, jet_marker) if entry not in text]
    text, changed = re.subn(r"(?m)^(\s*)aaptOptions\s*\{\s*$",
                            lambda m: m[0] + "".join("\n" + m[1] + "    " + entry for entry in needed),
                            text, count=1)
    if changed != 1:
        raise ValueError("Godot template lacks aaptOptions; cannot guarantee directly seekable CHA")
    path.write_text(text, encoding="utf-8")


def make_banner(path: Path, root: Path, variant: str = "android") -> None:
    # Launcher banner uses existing Fight Clash artwork and project font.
    path.parent.mkdir(parents=True, exist_ok=True)
    image = Image.new("RGB", (320, 180), "#10182d")
    paint = ImageDraw.Draw(image)
    paint.polygon([(0, 180), (124, 0), (191, 0), (67, 180)], fill="#192542")
    paint.rectangle((0, 171, 320, 180), fill="#f25872")
    icon = Image.open(root / "assets/icon/icon_192.png").convert("RGBA")
    icon.thumbnail((128, 128), getattr(Image, "Resampling", Image).LANCZOS)
    image.paste(icon, (12, 26), icon)
    font = root / "assets/fonts/Poppins-Regular.ttf"
    title = ImageFont.truetype(str(font), 25)
    subtitle = ImageFont.truetype(str(font), 16)
    paint.text((148, 40), "FIGHT", font=title, fill="#f5f7fa")
    paint.text((148, 73), "CLASH", font=title, fill="#f25872")
    paint.text((148, 116), ("FIRE TV" if variant == "fire" else "ANDROID TV"), font=subtitle, fill="#d3defa")
    image.save(path)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build_path", type=Path)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--variant", choices=("android", "fire"), default="android")
    args = parser.parse_args()
    patch_manifest(args.build_path / "AndroidManifest.xml")
    patch_gradle(args.build_path / "build.gradle")
    # The default resource is needed for launchers/aapt using a density-neutral config.
    for drawable in ("drawable", "drawable-xhdpi"):
        make_banner(args.build_path / f"res/{drawable}/fightclash_tv_banner.png", args.root, args.variant)


if __name__ == "__main__":
    main()
