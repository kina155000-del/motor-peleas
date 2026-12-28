"""Local deterministic real Godot HTTPRequest test; no outside network."""
import hashlib
import io
import zipfile
import re
import http.server
import json
import os
from pathlib import Path
import subprocess
import tempfile
import threading
import time

ROOT=Path(__file__).resolve().parents[1]
PACKAGE=(ROOT/"samples/sombra.cha").read_bytes()
CATALOG=json.dumps({"schema":1,"api":1,"repository":"kina155000-del/motor-peleas",
    "source_commit":"a"*40,"characters":[{"id":"sombra","name":"Sombra",
    "version":"1.0.0","api":1,"latest":True,"size":len(PACKAGE),
    "sha256":hashlib.sha256(PACKAGE).hexdigest(),"file":"sombra.cha"}]}).encode()

def bulk_package(id,version="1.0.0",permissions=()):
    src=zipfile.ZipFile(io.BytesIO(PACKAGE))
    out=io.BytesIO()
    with zipfile.ZipFile(out,"w",compression=zipfile.ZIP_DEFLATED) as dst:
        for name in src.namelist():
            data=src.read(name)
            if name=="manifest.json":
                manifest=json.loads(data)
                manifest.update(id=id,version=version,permissions=list(permissions))
                data=json.dumps(manifest).encode()
            dst.writestr(name,data)
    src.close()
    return out.getvalue()

BULK_PACKAGES={id:bulk_package(id, "1.1.0" if id=="sombra" else "1.0.0",
                             ("spawn",) if id=="bulk_perm" else ())
               for id in ("bulk_first","bulk_bad","bulk_perm","sombra","bulk_missing","bulk_last","bulk_slow")}
BULK_ROWS=[{"id":id,"name":id,"version":"1.1.0" if id=="sombra" else "1.0.0",
            "api":1,"latest":True,"size":len(data),"sha256":hashlib.sha256(data).hexdigest(),
            "file":id+".cha"} for id,data in BULK_PACKAGES.items()]
BULK_CATALOG=json.dumps({"schema":1,"api":1,"repository":"kina155000-del/motor-peleas",
                         "source_commit":"b"*40,"characters":BULK_ROWS}).encode()

class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self,*args): pass
    def do_GET(self):
        data=PACKAGE
        code=200
        length=None
        if self.path=="/catalog": data=CATALOG
        elif self.path=="/bulk_catalog": data=BULK_CATALOG
        elif self.path.startswith("/bulk/"):
            id=self.path.split("/")[-1].removesuffix(".cha")
            data=BULK_PACKAGES[id]
            if id=="bulk_bad": data=data[:-1]+bytes([data[-1]^1])
            if id=="bulk_missing": code=404;data=b"missing"
            if id=="bulk_slow": time.sleep(1.0)
        elif self.path=="/malformed": data=b"{broken"
        elif self.path=="/missing": code=404;data=b"missing"
        elif self.path=="/redirect": code=302;data=b""
        elif self.path=="/oversized": data=PACKAGE+b"x"
        elif self.path=="/partial": length=len(PACKAGE);data=PACKAGE[:128]
        elif self.path=="/slow": time.sleep(1.0)
        elif self.path=="/corrupt": data=PACKAGE[:-1]+bytes([PACKAGE[-1]^1])
        elif self.path!="/package": code=404;data=b"unknown"
        try:
            self.send_response(code)
            if code==302:self.send_header("Location","/package")
            self.send_header("Content-Length",str(length if length is not None else len(data)))
            self.send_header("Connection","close")
            self.end_headers()
            self.wfile.write(data)
        except (BrokenPipeError,ConnectionResetError): pass

def main():
    server=http.server.ThreadingHTTPServer(("127.0.0.1",0),Handler)
    threading.Thread(target=server.serve_forever,daemon=True).start()
    try:
        with tempfile.TemporaryDirectory(prefix="fightclash-transport-") as tmp:
            env=os.environ.copy()
            env.update(XDG_DATA_HOME=tmp,REPO_TRANSPORT_TEST_URL="http://127.0.0.1:%d"%server.server_port)
            result=subprocess.run([env.get("GODOT_BIN","godot"),"--headless","--path",str(ROOT),
              "res://tests/repo_transport.tscn"],env=env,stdout=subprocess.PIPE,
              stderr=subprocess.STDOUT,text=True,timeout=60)
            print(result.stdout,end="")
            if result.returncode or not re.search(r"REPO TRANSPORT TOTAL [0-9]+ FAILS 0",result.stdout) or "SCRIPT ERROR" in result.stdout:
                raise SystemExit(1)
    finally:
        server.shutdown();server.server_close()
if __name__=="__main__":main()
