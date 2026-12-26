"""Non-blocking JSON-lines server on 127.0.0.1, polled from Live's main thread.

Port and a random token are written to a file only the user can read. Requests
without the token are dropped, so web pages or other users cannot drive Live.
"""
import hmac
import inspect
import json
import os
import secrets
import socket

INFO = os.path.expanduser("~/Library/Application Support/GroovePilot/bridge.json")
MAX_REQUEST = 1 << 20


class Bridge(object):
    def __init__(self, handler, log, info_path=None):
        self._handler = handler
        self._log = log
        self._info = info_path or os.environ.get("GROOVEPILOT_INFO") or INFO
        self._token = secrets.token_hex(24)
        self._clients = {}
        self._job = None  # (generator, client): one long request at a time, others wait
        self._server = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self._server.bind(("127.0.0.1", 0))
        self._server.listen(4)
        self._server.setblocking(False)
        self.port = self._server.getsockname()[1]
        os.makedirs(os.path.dirname(self._info), exist_ok=True)
        tmp = "%s.%d" % (self._info, os.getpid())
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as f:
            json.dump({"port": self.port, "token": self._token}, f)
        os.replace(tmp, self._info)

    def poll(self):
        while True:
            try:
                c, _ = self._server.accept()
            except (BlockingIOError, OSError):
                break
            c.setblocking(False)
            self._clients[c] = [b"", b""]  # incoming, outgoing
        self._step()
        for c in list(self._clients):
            self._serve(c)

    def _step(self):
        if self._job is None:
            return
        gen, c = self._job
        try:
            next(gen)
            return
        except StopIteration as stop:
            res = stop.value
        except Exception as e:
            res = self._failed(e)
        self._job = None
        self._reply(c, res)

    def _failed(self, e):
        self._log("GroovePilot: %r" % (e,))
        return {"ok": False, "error": str(e) or repr(e)}

    def _reply(self, c, res):
        if c in self._clients:
            self._clients[c][1] += json.dumps(res).encode("utf-8") + b"\n"

    def _serve(self, c):
        buf = self._clients[c]
        closed = False
        try:
            while True:
                data = c.recv(65536)
                if not data:
                    closed = True
                    break
                buf[0] += data
                if len(buf[0]) > MAX_REQUEST:
                    return self._drop(c)
        except BlockingIOError:
            pass
        except OSError:
            return self._drop(c)
        while self._job is None and b"\n" in buf[0]:
            line, buf[0] = buf[0].split(b"\n", 1)
            try:
                req = json.loads(line.decode("utf-8"))
                ok = hmac.compare_digest(str(req.get("token", "")).encode(), self._token.encode())
            except Exception:
                ok = False
            if not ok:
                return self._drop(c)
            try:
                res = self._handler(req)
            except Exception as e:
                res = self._failed(e)
            if inspect.isgenerator(res):
                self._job = (res, c)
                self._step()
            else:
                self._reply(c, res)
        try:
            while buf[1]:
                buf[1] = buf[1][c.send(buf[1]):]
        except BlockingIOError:
            return
        except OSError:
            return self._drop(c)
        if closed:
            self._drop(c)

    def _drop(self, c):
        self._clients.pop(c, None)
        try:
            c.close()
        except OSError:
            pass

    def close(self):
        if self._job is not None:
            self._job[0].close()
        for c in list(self._clients):
            self._drop(c)
        self._server.close()
        try:
            with open(self._info) as f:
                mine = json.load(f).get("token") == self._token
            if mine:
                os.remove(self._info)
        except (OSError, ValueError):
            pass
