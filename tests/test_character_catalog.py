import importlib.util
import json
import tempfile
import unittest
import zipfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location("catalog_build",ROOT/"tools"/"character_catalog"/"build.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
def fixture(path,ident="test_char",version="1.0.0",wrapper="",bad=None):
    path.parent.mkdir(parents=True,exist_ok=True)
    with zipfile.ZipFile(path,"w",zipfile.ZIP_DEFLATED) as z:
        z.writestr(wrapper+"manifest.json",json.dumps({"id":ident,"name":"Prueba","version":version,"api_version":1,"permissions":[]}))
        z.writestr(wrapper+"character.json",json.dumps({"stats":{"health":1000},"slots":{k:k+".json" for k in m.SLOTS}}))
        for key in m.SLOTS:z.writestr(wrapper+key+".json","{}")
        if bad:z.writestr(bad,"mal")
class CatalogTests(unittest.TestCase):
    def setUp(self):
        self.t=tempfile.TemporaryDirectory()
        self.r=Path(self.t.name);self.source=self.r/"packs";self.source.mkdir()
        self.site=self.r/"site";self.release=self.r/"release"
        self.index=ROOT/"index.html"
    def tearDown(self):self.t.cleanup()
    def build(self,results=None):
        return m.build(self.source,self.site,self.release,"user/repo","characters-1","123","2026-12-25T00:00:00Z",self.index,results)
    def test_recursive_preserves_packages_and_latest(self):
        a=self.source/"A.CHA";fixture(a,version="1.9.0")
        b=self.source/"child"/"B.zip";fixture(b,version="1.10.0",wrapper="folder/")
        c=self.source/"others"/"C.cha";fixture(c,ident="another_char")
        d=self.source/"duplicate.zip";d.write_bytes(b.read_bytes())
        out=self.build()
        self.assertEqual(len(out["characters"]),3)
        self.assertEqual(out["bulk"]["count"],2)
        recommended=[r for r in out["characters"] if r["id"]=="test_char" and r["latest"]][0]
        self.assertEqual(recommended["version"],"1.10.0")
        self.assertEqual((self.release/recommended["asset"]).read_bytes(),b.read_bytes())
        with zipfile.ZipFile(self.release/"FightClash-Personajes.zip") as z:
            self.assertEqual(set(z.namelist()),{"test_char.zip","another_char.cha"})
            self.assertEqual(z.read("test_char.zip"),b.read_bytes())
        self.assertTrue((self.site/"index.html").exists())
        self.assertTrue((self.release/"SHA256SUMS.txt").exists())
        self.assertFalse(any(p.suffix in (".CHA",".cha",".zip") for p in self.site.rglob("*")))
    def test_bad_archives(self):
        fixture(self.source/"traversal.cha",bad="../escape")
        (self.source/"broken.zip").write_bytes(b"not zip")
        fixture(self.source/"good.cha")
        o=self.build()
        self.assertEqual(len(o["characters"]),1)
        self.assertEqual(len(o["invalid"]),2)
        self.assertEqual(o["bulk"]["count"],1)
    def test_engine_rejection_never_published(self):
        fixture(self.source/"good.cha");fixture(self.source/"reject.cha",ident="bad_char")
        o=self.build({"good.cha":{"ok":True,"warnings":["test warning"]},"reject.cha":{"ok":False,"error":"invalid skill"}})
        self.assertEqual(len(o["characters"]),1);self.assertEqual(o["invalid"][0]["reason"],"invalid skill")
        self.assertEqual(o["characters"][0]["warnings"],["test warning"])
    def test_publish_engine_normalized_version_without_changing_source(self):
        pack=self.source/"long.cha";fixture(pack,version="version-123456789012345")
        original=pack.read_bytes()
        o=self.build({"long.cha":{"ok":True,"warnings":[],"engine_version":"version-12345678"}})
        row=o["characters"][0]
        self.assertEqual(row["version"],"version-123456789012345")
        self.assertEqual(row["engine_version"],"version-12345678")
        self.assertEqual((self.release/row["asset"]).read_bytes(),original)
        self.assertEqual(m.version_key("v1.02"),m.version_key("1.2"))
        self.assertLess(m.version_key("alpha"),m.version_key("1"))
    def test_empty_no_bulk(self):
        o=self.build();self.assertIsNone(o["bulk"]);self.assertIsNone(o["release"])
        self.assertFalse((self.release/"FightClash-Personajes.zip").exists())
if __name__=="__main__":unittest.main()
