"""Send one request to the running Live. Usage: live.py '{"cmd":"state"}'"""
import json, os, socket, sys
def send(req, timeout=20):
    i = json.load(open(os.path.expanduser("~/Library/Application Support/GroovePilot/bridge.json")))
    c = socket.create_connection(("127.0.0.1", i["port"]), 3); c.settimeout(timeout)
    c.sendall(json.dumps(dict(req, token=i["token"])).encode() + b"\n")
    return json.loads(c.makefile().readline())
if __name__ == "__main__": print(json.dumps(send(json.loads(sys.argv[1])), ensure_ascii=False, indent=1))
