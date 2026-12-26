"""Stands in for PlugShelf: passes requests on to a test copy, but plays it a file instead of Live. Usage: PORT TARGET_PORT FILE"""
import http.server, json, sys, urllib.request
PORT, TARGET, SONG = int(sys.argv[1]), sys.argv[2], sys.argv[3]
class H(http.server.BaseHTTPRequestHandler):
    def go(self):
        n = int(self.headers.get("Content-Length") or 0); body = self.rfile.read(n) if n else None
        if self.path == "/api/listen/start": body = json.dumps({"kind": "file", "path": SONG}).encode()
        r = urllib.request.Request("http://127.0.0.1:%s%s" % (TARGET, self.path), data=body, method=self.command, headers={"X-PlugShelf": self.headers.get("X-PlugShelf") or ""})
        o = json.load(urllib.request.urlopen(r))
        if self.path.startswith("/api/listen") and "state" in o: o["ready"] = True
        if self.path == "/api/user": o.setdefault("settings", {})["songStyle"] = "electronic"
        b = json.dumps(o).encode(); self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    do_GET = do_POST = go
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
