"""Real HTTPRequest transport regression test without external services."""
import http.server,os,subprocess,threading,tempfile,re,time
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
DATA=b"Fight Clash official transport fixture"
class Fixture(http.server.BaseHTTPRequestHandler):
    def log_message(self,*args):pass
    def do_GET(self):
        data=DATA
        code=200
        if self.path=="/missing": code=404;data=b"missing"
        elif self.path=="/untrusted": code=302;data=b""
        elif self.path=="/oversized": data=DATA+b"x"
        elif self.path=="/partial": data=DATA[:8]
        elif self.path=="/corrupt": data=DATA[:-1]+b"x"
        elif self.path=="/slow": time.sleep(1)
        try:
            self.send_response(code)
            if code==302:self.send_header("Location","https://example.invalid/asset")
            self.send_header("Content-Length",str(len(DATA) if self.path=="/partial" else len(data)))
            self.send_header("Connection","close")
            self.end_headers()
            self.wfile.write(data)
        except (BrokenPipeError,ConnectionResetError):pass
def main():
    server=http.server.ThreadingHTTPServer(("127.0.0.1",0),Fixture)
    threading.Thread(target=server.serve_forever,daemon=True).start()
    try:
        with tempfile.TemporaryDirectory() as tmp:
            env=dict(os.environ,XDG_DATA_HOME=tmp,ENGINE_TRANSPORT_TEST_URL=f"http://127.0.0.1:{server.server_port}")
            p=subprocess.run([env.get("GODOT_BIN","godot"),"--headless","--path",str(ROOT),"res://tests/engine_update_transport.tscn"],env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=60)
            print(p.stdout,end="")
            if p.returncode or not re.search(r"ENGINE TRANSPORT TOTAL [0-9]+ FAILS 0",p.stdout) or "SCRIPT ERROR" in p.stdout:raise SystemExit(1)
    finally:server.shutdown();server.server_close()
if __name__=="__main__":main()
