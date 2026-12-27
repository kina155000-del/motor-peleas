import configparser
import os
from pathlib import Path
import sys
import tempfile
import unittest
import zipfile
import xml.etree.ElementTree as ET

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from prepare_android_tv import A, patch_manifest, patch_gradle, make_banner
from verify_android_tv import verify, verify_banner

MANIFEST = """<manifest xmlns:android="http://schemas.android.com/apk/res/android">
<uses-feature android:name="android.hardware.touchscreen" android:required="true"/>
<application android:label="Fight Clash"><activity android:name=".GodotApp">
<intent-filter><action android:name="android.intent.action.MAIN"/>
<category android:name="android.intent.category.LAUNCHER"/></intent-filter>
</activity></application></manifest>"""


class AndroidTVTest(unittest.TestCase):
    def test_preset_is_independent(self):
        cfg = configparser.ConfigParser(interpolation=None)
        cfg.read(ROOT / "export_presets.cfg")
        p = cfg["preset.4"]
        o = cfg["preset.4.options"]
        self.assertEqual(p["name"], '"Android TV"')
        suffix = os.environ.get("BUNDLE_PACKAGE_SUFFIX", "")
        self.assertIn(suffix, ("", ".complete"))
        self.assertEqual(o["package/unique_name"], f'"com.kina.motorpeleas.tv{suffix}"')
        self.assertEqual(o["package/show_in_android_tv"], "true")
        self.assertEqual(o["gradle_build/use_gradle_build"], "true")
        for i in (0, 3):
            self.assertEqual(cfg[f"preset.{i}.options"]["package/show_in_android_tv"], "false")
        self.assertEqual(o["architectures/armeabi-v7a"], "true")
        self.assertEqual(o["architectures/arm64-v8a"], "true")
        self.assertIn("character-packs/**", p["exclude_filter"])
        fire = cfg["preset.5"]
        fo = cfg["preset.5.options"]
        self.assertEqual(fire["name"], '"Fire TV"')
        self.assertEqual(fo["package/unique_name"], f'"com.kina.motorpeleas.firetv{suffix}"')
        feature = ",bundled_roster" if suffix else ""
        self.assertEqual(p["custom_features"], f'"android_tv{feature}"')
        self.assertEqual(fire["custom_features"], f'"android_tv,fire_tv{feature}"')
        self.assertEqual(cfg["preset.0.options"]["package/unique_name"], f'"com.kina.motorpeleas{suffix}"')
        self.assertEqual(cfg["preset.3.options"]["package/unique_name"], f'"com.kina.motorpeleas.lite{suffix}"')
        self.assertEqual(cfg["preset.0"]["custom_features"], f'"{feature.lstrip(",")}"')
        self.assertEqual(cfg["preset.3"]["custom_features"], f'"mobile_lite{feature}"')
        for i in (0, 3, 4, 5):
            self.assertIn("tests/**", cfg[f"preset.{i}"]["exclude_filter"])
            self.assertIn("*.json", cfg[f"preset.{i}"]["include_filter"])
            if suffix:
                self.assertIn("bundled_characters/*.cha.jet", cfg[f"preset.{i}"]["include_filter"])
                self.assertNotIn("bundled_characters/**", cfg[f"preset.{i}"]["exclude_filter"])
            else:
                self.assertIn("bundled_characters/**", cfg[f"preset.{i}"]["exclude_filter"])
            self.assertEqual(cfg[f"preset.{i}.options"]["architectures/arm64-v8a"], "true")
            self.assertEqual(cfg[f"preset.{i}.options"]["architectures/armeabi-v7a"], "true")
        self.assertEqual(fo["gradle_build/min_sdk"], '"21"')
        self.assertEqual(fo["package/show_in_android_tv"], "true")

    def test_gradle_keeps_character_archives_seekable(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "build.gradle"
            path.write_text('android {\n    defaultConfig {\n        aaptOptions {\n            ignoreAssetsPattern "existing"\n        }\n    }\n}\n')
            patch_gradle(path)
            first = path.read_text()
            self.assertIn('noCompress "cha"', first)
            self.assertIn('noCompress "jet"', first)
            self.assertIn('ignoreAssetsPattern "existing"', first)
            patch_gradle(path)
            self.assertEqual(first, path.read_text())

    def test_manifest_preserves_mobile_launcher(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "AndroidManifest.xml"
            path.write_text(MANIFEST)
            patch_manifest(path)
            patch_manifest(path)  # repeat safely
            root = ET.parse(path).getroot()
            app = root.find("application")
            cats = [e.get(A+"name") for e in app.findall("activity/intent-filter/category")]
            self.assertCountEqual(cats, ["android.intent.category.LAUNCHER", "android.intent.category.LEANBACK_LAUNCHER"])
            self.assertEqual(app.get(A+"banner"), "@drawable/fightclash_tv_banner")
            self.assertEqual(app.find("activity").get(A+"banner"), app.get(A+"banner"))
            optional = {e.get(A+"name"): e.get(A+"required") for e in root.findall("uses-feature")}
            self.assertEqual(optional, {name: "false" for name in
                ("android.hardware.touchscreen", "android.hardware.gamepad", "android.software.leanback")})

    def test_banner_dimensions(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "banner.png"
            make_banner(path, ROOT)
            with Image.open(path) as image:
                self.assertEqual(image.size, (320, 180))
                self.assertEqual(image.format, "PNG")

    def test_compiled_manifest_validator(self):
        dump = "\n".join('  E: uses-feature (line=1)\n    A: android:name(0x01010003)="%s" (Raw: "%s")\n    A: android:required(0x0101028e)=(type 0x12)0x0' % (feature, feature)
                         for feature in ("android.hardware.touchscreen", "android.hardware.gamepad", "android.software.leanback"))
        dump += '\n  E: application (line=2)\n    A: android:banner(0x010103f2)=@0x7f080001\n    E: activity (line=3)\n      A: android:banner(0x010103f2)=@0x7f080001\n      E: intent-filter (line=4)\n        E: category (line=5)\n          A: android:name(0x01010003)="android.intent.category.LEANBACK_LAUNCHER"\n'
        verify(dump)
        for broken in (dump.replace('0x12)0x0', '0x12)0xffffffff', 1),
                       dump.replace('LEANBACK_LAUNCHER', 'LAUNCHER'),
                       dump.replace('android:banner', 'android:icon'),
                       dump.replace('@0x7f080001', '@0x7f080002', 1)):
            with self.assertRaises(ValueError):
                verify(broken)

    def test_resolved_banner_in_apk_handles_shortened_resource_path(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            android = root / "android.png"
            fire = root / "fire.png"
            make_banner(android, ROOT)
            make_banner(fire, ROOT, "fire")
            self.assertNotEqual(android.read_bytes(), fire.read_bytes())
            apk = root / "fake.apk"
            with zipfile.ZipFile(apk, "w") as archive:
                archive.write(fire, "res/a7.png")
            badging = "leanback-launchable-activity: name='GodotApp' label='Fight Clash Fire TV' icon='' banner='res/a7.png'"
            verify_banner(badging, apk, fire)
            with self.assertRaises(ValueError):
                verify_banner(badging, apk, android)
            with self.assertRaises(ValueError):
                verify_banner(badging.replace("res/a7.png", ""), apk, fire)

    def test_release_requires_tv_apk(self):
        workflow = (ROOT / ".github/workflows/build.yml").read_text()
        self.assertIn('--export-release "Android TV" build/android/FightClash-AndroidTV.apk', workflow)
        self.assertIn("dist/FightClash-AndroidTV/FightClash-AndroidTV.apk", workflow)
        self.assertIn('dist/FightClash-FireTV/FightClash-FireTV.apk', workflow)
        self.assertIn('--export-release "Fire TV" build/android/FightClash-FireTV.apk', workflow)
        self.assertIn('--export-release "Android" build/android/FightClash.apk', workflow)
        self.assertIn("build/android/FightClash-LowEnd.apk build/android/FightClash-AndroidTV.apk build/android/FightClash-FireTV.apk", workflow)


if __name__ == "__main__":
    unittest.main()
