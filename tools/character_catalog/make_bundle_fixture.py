#!/usr/bin/env python3
"""Generate a harmless demo catalog solely for CI verification, never release."""
import argparse
import json
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

def make(output, icon):
    output.mkdir(parents=True,exist_ok=True)
    for ident,version,filename,wrapper in [
        ("bundle_ci_blue","1.0","old.cha",""),
        ("bundle_ci_blue","1.10","nested/new.ZIP","wrapper/"),
        ("bundle_ci_red","2.0","red.CHA",""),
        ("palito","2.0","collision.cha",""),
    ]:
        path=output/filename
        path.parent.mkdir(parents=True,exist_ok=True)
        with ZipFile(path,"w",ZIP_DEFLATED) as z:
            def j(name, data): z.writestr(wrapper+name,json.dumps(data))
            j("manifest.json",{"id":ident,"name":"Prueba "+ident,"version":version,"api_version":1,"author":"CI","permissions":[]})
            c={"name":"Prueba "+ident,"visual_mode":"stickman","color":"#0c7dff",
               "stats":{"health":1000,"width":50,"height":120,"speed":5,"jump":12,"energy_max":100},
               "portrait":"assets/p.png","slots":{}}
            for slot in ("ataque_1","ataque_2","ataque_3","ulti"):
                c["slots"][slot]="skills/"+slot+".json"
                j(c["slots"][slot],{"id":slot,"kind":"melee","startup":8,"active":4,"recovery":12,
                  "cost":0,"gain":0,"damage":[{"type":"physical","amount":40}],"hitbox":{"x":10,"y":-100,"w":80,"h":80}})
            c["slots"]["escudo"]="skills/escudo.json"
            j(c["slots"]["escudo"],{"id":"escudo","name":"Guard","meter":100,"regen":0.4,"mitigation":0.5})
            j("character.json",c)
            z.write(icon,wrapper+"assets/p.png")
    (output/"corrupt.zip").write_bytes(b"not a zip")
if __name__=="__main__":
    ap=argparse.ArgumentParser()
    ap.add_argument("output",type=Path)
    a=ap.parse_args()
    make(a.output,Path(__file__).resolve().parents[2]/"assets/icon/icon_192.png")
