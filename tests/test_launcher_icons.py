import configparser
from pathlib import Path
import os, subprocess, sys, tempfile, unittest, zipfile
from PIL import Image
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"tools"))
from patch_pe_icon import read_ico
from verify_launcher_apk import verify

class LauncherIcons(unittest.TestCase):
    def test_sizes_and_adaptive_safe_area(self):
        assets=ROOT/"assets/icon"
        for n,w in [("icon_192.png",192),("bg_432.png",432),("fg_432.png",432),("mono_432.png",432)]:
            with Image.open(assets/n) as im:self.assertEqual(im.size,(w,w))
        with Image.open(assets/"fg_432.png") as im:
            a=im.getchannel("A")
            self.assertTrue(all((x-215.5)**2+(y-215.5)**2<=132**2 for y in range(432) for x in range(432) if a.getpixel((x,y))>8))
        with Image.open(assets/"mono_432.png") as im:
            self.assertIsNotNone(im.getchannel("A").getbbox())
            self.assertEqual(im.getchannel("A").getpixel((0,0)),0)
        with Image.open(ROOT/"icon.png") as im:self.assertEqual(im.size,(512,512))

    def test_distinct_multisize_windows_icons(self):
        files=[ROOT/"assets/icon/game.ico",ROOT/"assets/icon/ia.ico",ROOT/"tools/character_studio/icon.ico",ROOT/"tools/audio_studio/icon.ico"]
        payloads=[]
        for f in files:
            ico=read_ico(f)
            self.assertEqual(set(ico),{(n,n) for n in (16,32,48,64,128,256)})
            with Image.open(f) as im:self.assertEqual(im.size,(256,256))
            payloads.append(ico[(256,256)][2])
        self.assertEqual(len(set(payloads)),4)

    def test_every_preset_uses_new_layers(self):
        cfg=configparser.ConfigParser(interpolation=None);cfg.read(ROOT/"export_presets.cfg")
        for i in [0,3,4,5]:
            opt=cfg[f"preset.{i}.options"]
            for k,n in [("main_192x192","icon_192.png"),("adaptive_foreground_432x432","fg_432.png"),("adaptive_background_432x432","bg_432.png"),("adaptive_monochrome_432x432","mono_432.png")]:
                self.assertEqual(opt["launcher_icons/"+k],f'"res://assets/icon/{n}"')
        self.assertEqual(cfg["preset.1.options"]["application/icon"],'"res://assets/icon/game.ico"')

    def test_obfuscated_apk_layers(self):
        root=ROOT/"assets/icon"
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/"apk.zip"
            with zipfile.ZipFile(p,"w") as z:
                for i,n in enumerate(["icon_192.png","fg_432.png","bg_432.png","mono_432.png"]):
                    z.write(root/n,f"res/{i:x}.png")
            verify(p,root)
            with zipfile.ZipFile(p,"w") as z:z.write(root/"bg_432.png","res/a.png")
            with self.assertRaises(ValueError):verify(p,root)

    def test_native_linux_shortcut_is_optional_and_per_user(self):
        with tempfile.TemporaryDirectory() as d:
            r=Path(d)/"Game space";r.mkdir()
            (r/"FightClash.x86_64").touch()
            (r/"FightClash.png").write_bytes((ROOT/"icon.png").read_bytes())
            helper=r/"Instalar-acceso-Linux.py";helper.write_bytes((ROOT/"tools/install_linux_launcher.py").read_bytes())
            data=Path(d)/"xdg"
            subprocess.run([sys.executable,str(helper)],env={**os.environ,"XDG_DATA_HOME":str(data)},check=True,capture_output=True)
            p=next((data/"applications").glob("*.desktop"))
            text=p.read_text()
            self.assertIn('Exec="'+str(r/"FightClash.x86_64")+'"',text)
            self.assertIn("Icon="+str(r/"FightClash.png"),text)

if __name__=="__main__":unittest.main()
