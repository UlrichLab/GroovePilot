"""Stands in for PlugShelf in tests of the chains: reading goes to a running PlugShelf, building a rack is only pretended.
With FILE (and a test copy of PlugShelf as target) it listens to that file instead of Live. Usage: PORT [TARGET_PORT [FILE]]"""
import http.server, json, sys, urllib.request
PORT, TARGET, SONG, LOG, SHOWN = int(sys.argv[1]), sys.argv[2] if len(sys.argv) > 2 else "47900", sys.argv[3] if len(sys.argv) > 3 else None, [], []
class H(http.server.BaseHTTPRequestHandler):
    def send(self, b):
        self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        if self.path == "/built": return self.send(json.dumps(LOG).encode())
        if self.path == "/api/rack/build":
            inst = bool(LOG) and any(s["role"] == "inst" for s in LOG[-1]["slots"])
            path = "/x/User Library/Presets/" + ("Instruments/Instrument Rack/PlugShelf Instruments/Groove Synth.adg" if inst else "Audio Effects/Audio Effect Rack/PlugShelf/Groove Probe.adg")
            return self.send(json.dumps({"running": False, "result": {"ok": True, "path": path, "instrument": inst, "skipped": [], "macros": []}}).encode())
        if self.path == "/shown": return self.send(json.dumps(SHOWN).encode())
        if self.path.startswith("/api/listen") and SONG:
            o = json.loads(urllib.request.urlopen("http://127.0.0.1:%s%s" % (TARGET, self.path)).read()); o["ready"] = True
            return self.send(json.dumps(o).encode())
        self.send(urllib.request.urlopen("http://127.0.0.1:%s%s" % (TARGET, self.path)).read())
    def do_POST(self):
        b = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)) or b"{}")
        if self.path in ("/api/freq", "/api/analyzer"):
            SHOWN.append([self.path, b])
            return self.send(json.dumps({"ok": True, "found": b.get("alone") in ("", None, "Bass")} if "alone" in b else {"ok": True}).encode())
        if self.path.startswith("/api/listen/") and SONG:
            if self.path.endswith("start"): b = {"kind": "file", "path": SONG}
            r = urllib.request.Request("http://127.0.0.1:%s%s" % (TARGET, self.path), data=json.dumps(b).encode(), headers={"X-PlugShelf": "1"})
            return self.send(urllib.request.urlopen(r).read())
        if self.path == "/api/rack/build":
            assert b["load"] is False
            LOG.append(b)
        self.send(b'{"ok":true,"macros":[],"macroValues":[]}')
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
