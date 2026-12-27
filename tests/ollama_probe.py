"""Pretends to be Ollama, to test the way to the local AI without a model: every request gets "track 1, 1.5 dB quieter".
Usage: python3 tests/ollama_probe.py &  then GROOVEPILOT_LOCAL=1 GROOVEPILOT_OLLAMA=http://127.0.0.1:11999 ... --ask "…" """
import json,sys
from http.server import *
class H(BaseHTTPRequestHandler):
    def log_message(s,*a): pass
    def out(s,o): b=json.dumps(o).encode(); s.send_response(200); s.send_header("Content-Length",str(len(b))); s.end_headers(); s.wfile.write(b)
    def do_GET(s): s.out({"models":[{"name":"test-model","size":6800000000}]})
    def do_POST(s):
        q=json.loads(s.rfile.read(int(s.headers["Content-Length"]))); print(q["model"],len(q["messages"][0]["content"]),len(q["messages"][1]["content"]),file=sys.stderr,flush=True)
        s.out({"message":{"content":json.dumps({"reply":"","actions":[{"op":"volume","tracks":["1"],"change_db":-1.5}]})}})
HTTPServer(("127.0.0.1",11999),H).serve_forever()
