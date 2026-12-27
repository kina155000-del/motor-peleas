import hashlib
import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"tools"/"character_catalog"))
import prepare_bundle as b

class BundleTests(unittest.TestCase):
    def test_latest_valid_engine_version(self):
        rows=[{"id":"a", "version":"1.9", "file":"older.cha"},
              {"id":"a", "version":"1.10", "file":"new.zip"},
              {"id":"a", "version":"2.0", "file":"broken.cha"},
              {"id":"z", "version":"1", "file":"other.cha"}]
        rejected=[]
        chosen=b.select(rows,{r["file"]:{"ok":r["file"]!="broken.cha"} for r in rows},rejected)
        self.assertEqual([r["file"] for r in chosen],["new.zip","other.cha"])
        self.assertEqual(len(rejected),1)
    def test_bundle_version_matches_engine_metadata(self):
        rows=[{"id":"a","version":"version-123456789012345","file":"long.cha"}]
        result=b.select(rows,{"long.cha":{"ok":True,"engine_version":"version-12345678"}},[])
        self.assertEqual(result[0]["version"],"version-12345678")
    def test_presets_keep_profiles_and_unique_names(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/"export_presets.cfg"
            p.write_bytes((ROOT/"export_presets.cfg").read_bytes())
            b.modify_presets(p)
            output=p.read_text()
            self.assertIn('custom_features="mobile_lite,bundled_roster"',output)
            self.assertIn('custom_features="android_tv,bundled_roster"',output)
            self.assertIn('custom_features="android_tv,fire_tv,bundled_roster"',output)
            for id in ["com.kina.motorpeleas","com.kina.motorpeleas.lite","com.kina.motorpeleas.tv","com.kina.motorpeleas.firetv"]:
                self.assertIn('package/unique_name="'+id+'.complete"',output)
            self.assertEqual(output.count("bundled_characters/*.cha.jet"),6)
            for label in ["Fight Clash", "Fight Clash Lite", "Fight Clash TV", "Fight Clash Fire TV"]:
                self.assertIn('package/name="'+label+' / Personajes cargados"',output)
            b.modify_presets(p)
            self.assertEqual(output,p.read_text())
    def test_empty_source_has_no_candidates(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            (root/"README.md").write_text("Only packages")
            self.assertEqual(b.scan(root),([],[]))
    def test_exact_apk_bytes_and_no_unexpected_packages(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp);manifest=p/"manifest.json";apk=p/"test.apk";payload=b"cha bytes"
            manifest.write_text(json.dumps({"characters":[{"id":"character","size":len(payload),"sha256":hashlib.sha256(payload).hexdigest()}]}))
            def make(value,extra=False):
                with zipfile.ZipFile(apk,"w") as z:
                    z.write(manifest,"assets/bundled_characters/manifest.json")
                    z.writestr("assets/bundled_characters/character.cha.jet",value)
                    if extra:z.writestr("assets/bundled_characters/mystery.cha.jet",b"extra")
            make(payload);b.verify_apk(manifest,apk)
            make(b"x"*len(payload))
            with self.assertRaises(ValueError):b.verify_apk(manifest,apk)
            make(payload,True)
            with self.assertRaises(ValueError):b.verify_apk(manifest,apk)

    def test_all_android_profiles_reject_compressed_archives_and_verify_index(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp); manifest=p/"manifest.json"; apk=p/"FightClash.apk"
            payload=b"character"; index=b"index"
            manifest.write_text(json.dumps({"characters":[{"id":"character","size":len(payload),
                "sha256":hashlib.sha256(payload).hexdigest(),"startup_index_sha256":hashlib.sha256(index).hexdigest()}]}))
            def make(compress, data=index):
                with zipfile.ZipFile(apk,"w",compression=compress) as z:
                    z.write(manifest,"assets/bundled_characters/manifest.json")
                    z.writestr("assets/bundled_characters/character.cha.jet",payload)
                    z.writestr("assets/bundled_characters/character.fci",data)
            for name in ("FightClash.apk","FightClash-LowEnd.apk","FightClash-AndroidTV.apk","FightClash-FireTV.apk"):
                apk=p/name
                make(zipfile.ZIP_STORED)
                b.verify_apk(manifest,apk)
                make(zipfile.ZIP_DEFLATED)
                with self.assertRaisesRegex(ValueError,"doblemente comprimido"): b.verify_apk(manifest,apk)
                make(zipfile.ZIP_STORED,b"wrong")
                with self.assertRaisesRegex(ValueError,"Índice"): b.verify_apk(manifest,apk)


if __name__=="__main__":unittest.main()
