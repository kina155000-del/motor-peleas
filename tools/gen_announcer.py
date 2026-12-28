#!/usr/bin/env python3
"""Generate compact, offline Spanish announcer banks from Piper (CC0 davefx dataset).
Usage: python tools/gen_announcer.py path/to/es_ES-davefx-medium.onnx
Requires piper-tts >= 1.5 and ffmpeg; no model needed at runtime or in CI.
"""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import wave
import zipfile

try:
    from piper_tts import PiperVoice
    from piper_tts.config import SynthesisConfig
except ImportError:
    from piper import PiperVoice
    from piper.config import SynthesisConfig

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/announcer"
# Pronunciation spellings only; on-screen names and identifiers remain unchanged.
PRONOUNCE = {
    "Ben 10":"Ben Diez", "Bowser":"Báuser", "Bumblebee":"Bámbolbi",
    "Byte Prime":"Bait Praim", "Darkseid":"Darksáid", "Darth Vader":"Dart Véider",
    "Dino Megazord":"Dino Megazord", "Doctor Doom":"Doctor Dum", "EVA-01":"Eva cero uno",
    "Gipsy Danger":"Yipsi Déinyer", "Hatsune Miku":"Jatsune Miku",
    "Hornet":"Jórnet", "Iron Man":"Aieron Man", "Jeffrey EP":"Yéfrey E Pe",
    "King Kong":"King Kong", "Mark Emperador":"Mark Emperador", "Megatron":"Megatrón",
    "Mewtwo":"Miutu", "Optimus Prime":"Óptimus Praim", "RX-78-2 Gundam":"Erre equis setenta y ocho dos Gándam",
    "Scorpion · Hanzo Hasashi":"Escorpión, Hanzo Hasashi", "Sentry":"Séntri",
    "Shadow":"Shádou", "Spider-Man":"Espáider Man", "Steve":"Estiv",
    "Sung Jinwoo":"Sung Yinú", "Superman":"Súperman", "Tung Tung Tung Sahur":"Tung Tung Tung Sajur",
}
FILTER = ("asetrate=20300,aresample=22050,highpass=f=65,equalizer=f=150:t=q:w=1.2:g=3,"
          "acompressor=threshold=0.1:ratio=2.2:attack=20:release=120,"
          "aecho=0.9:0.75:55|112:0.17|0.09,alimiter=limit=0.82")

def main():
    model = Path(sys.argv[1])
    voice = PiperVoice.load(model)
    config = SynthesisConfig(length_scale=1.08, noise_scale=.5, noise_w_scale=.333, sentence_silence=.22)
    rows = {x["id"]: x["name"] for x in json.loads((ROOT/"catalog.json").read_text())["characters"]}
    for file in (ROOT/"characters").glob("*/manifest.json"):
        x = json.loads(file.read_text()); rows[x["id"]] = x["name"]
    rows["__corner__"] = ""
    OUT.mkdir(parents=True, exist_ok=True)
    index = {}
    for offset in range(0, len(rows), 8):
        stem = f"voices_{offset//8:02d}.voicepack"
        with zipfile.ZipFile(OUT/stem, "w", zipfile.ZIP_STORED) as bank, tempfile.TemporaryDirectory() as tmp:
            for cid, name in sorted(rows.items())[offset:offset+8]:
                index[cid] = {"name":name, "bank":stem}
                for corner in ("left", "right"):
                    side = "izquierda" if corner == "left" else "derecha"
                    phrase = f"¡En la esquina {side}!"
                    if name: phrase += f" ¡{PRONOUNCE.get(name,name)}!"
                    wav = Path(tmp)/"voice.wav"; ogg=Path(tmp)/"voice.ogg"
                    with wave.open(str(wav),"wb") as f: voice.synthesize_wav(phrase, f, config)
                    subprocess.run(["ffmpeg","-hide_banner","-loglevel","error","-y","-i",str(wav),"-af",FILTER,"-c:a","libvorbis","-q:a","3",str(ogg)],check=True)
                    bank.writestr(f"{cid}_{corner}.ogg", ogg.read_bytes())
                print(cid, name, flush=True)
    (OUT/"index.json").write_text(json.dumps({"schema":1,"voices":index},ensure_ascii=False,indent=2)+"\n")
    print("Voice model SHA256:",hashlib.sha256(model.read_bytes()).hexdigest(),flush=True)
if __name__ == "__main__": main()
