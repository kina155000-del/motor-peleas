#!/usr/bin/env python3
"""Validate TV metadata and the resolved banner in the signed APK via aapt."""
from __future__ import annotations

import argparse
from io import BytesIO
from pathlib import Path
import re
import zipfile

from PIL import Image


def verify(dump: str) -> None:
    # Isolate each AAPT element's attributes, never attributes of descendants.
    elements = re.split(r"(?m)^\s*E: ", dump)[1:]
    features = {}
    launcher = False
    application_banner = None
    activity_banners = set()
    for element in elements:
        name = element.split()[0]
        if name == "uses-feature":
            feature = re.search(r'android:name(?:\([^)]*\))?="([^"]+)"', element)
            if feature:
                features[feature.group(1)] = element
        if name == "category" and 'android.intent.category.LEANBACK_LAUNCHER' in element:
            launcher = True
        banner = re.search(r'android:banner(?:\([^)]*\))?=@(0x[0-9a-fA-F]+)', element)
        if name == "application" and banner:
            application_banner = banner.group(1)
        if name == "activity" and banner:
            activity_banners.add(banner.group(1))
    for feature in ("android.hardware.touchscreen", "android.software.leanback",
                    "android.hardware.gamepad"):
        if not re.search(r"android:required(?:\([^)]*\))?=\(type 0x12\)0x0(?:\s|$)",
                         features.get(feature, "")):
            raise ValueError(f"TV: {feature} debe declararse opcional")
    if not launcher:
        raise ValueError("TV: falta la categoría LEANBACK_LAUNCHER")
    if not application_banner or application_banner not in activity_banners:
        raise ValueError("TV: aplicación y actividad deben compartir el banner")
    print("ANDROID TV MANIFEST OK")


def verify_banner(badging: str, apk: Path, expected: Path) -> None:
    # AAPT/Gradle may shorten paths in resources.arsc. Validate the resolved
    # launcher resource, not a presumed filename or density folder.
    match = re.search(r"(?m)^leanback-launchable-activity:.*?\bbanner='([^']+)'", badging)
    if not match or not match.group(1).startswith("res/"):
        raise ValueError("TV: el lanzador no resuelve el banner de la actividad")
    path = match.group(1)
    with zipfile.ZipFile(apk) as archive, Image.open(BytesIO(archive.read(path))) as actual, Image.open(expected) as reference:
        if actual.size != (320, 180) or actual.convert("RGB").tobytes() != reference.convert("RGB").tobytes():
            raise ValueError("TV: el banner empaquetado no coincide con el original 320x180")
    print(f"ANDROID TV BANNER OK: {path} 320x180")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifest", type=Path)
    parser.add_argument("badging", type=Path)
    parser.add_argument("apk", type=Path)
    parser.add_argument("expected", type=Path)
    args = parser.parse_args()
    verify(args.manifest.read_text(encoding="utf-8"))
    verify_banner(args.badging.read_text(encoding="utf-8"), args.apk, args.expected)
