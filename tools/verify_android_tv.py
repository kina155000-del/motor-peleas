#!/usr/bin/env python3
"""Validate TV metadata within the *compiled* AndroidManifest.xml via aapt."""
from pathlib import Path
import re
import sys


def verify(dump: str) -> None:
    # aapt represents element nodes as E:, attribute nodes as A:; isolate each
    # element's own attributes (not the attributes of its descendants).
    elements = re.split(r"(?m)^\s*E: ", dump)[1:]
    attrs = {}
    launcher = False
    banner = False
    for element in elements:
        name = element.split()[0]
        if name == "uses-feature":
            feature = re.search(r'android:name(?:\([^)]*\))?="([^"]+)"', element)
            if feature:
                attrs[feature.group(1)] = element
        if name == "category" and 'android.intent.category.LEANBACK_LAUNCHER' in element:
            launcher = True
        if name == "application" and re.search(r'android:banner(?:\([^)]*\))?=@0x[0-9a-fA-F]+', element):
            banner = True
    for feature in ("android.hardware.touchscreen", "android.software.leanback",
                    "android.hardware.gamepad"):
        if not re.search(r"android:required(?:\([^)]*\))?=\(type 0x12\)0x0(?:\s|$)",
                         attrs.get(feature, "")):
            raise ValueError(f"TV: {feature} debe declararse opcional")
    if not launcher:
        raise ValueError("TV: falta la categoría LEANBACK_LAUNCHER")
    if not banner:
        raise ValueError("TV: falta el banner de aplicación")
    print("ANDROID TV MANIFEST OK")


if __name__ == "__main__":
    verify(Path(sys.argv[1]).read_text(encoding="utf-8"))
