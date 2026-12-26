"""Ableton entry point. Everything runs on Live's main thread via a timer."""
import importlib

import Live
from _Framework.ControlSurface import ControlSurface

from . import arrange, cut, english, ops, util
from .bridge import Bridge


class GroovePilot(ControlSurface):
    def __init__(self, c_instance):
        super(GroovePilot, self).__init__(c_instance)
        self._app = Live.Application.get_application()
        self._engine = ops.Engine(self.song, self._app)
        self._bridge = Bridge(self._handle, self.log_message)
        self._timer = Live.Base.Timer(callback=self._tick, interval=20, repeat=True)
        self._timer.start()
        self.show_message("GroovePilot is ready")

    def _handle(self, req):
        if req.get("cmd") == "reload":  # use updated files without restarting Live
            for m in (english, util, arrange, cut, ops):
                importlib.reload(m)
            old, self._engine = self._engine, ops.Engine(self.song, self._app)
            self._engine.adopt(old)
            return {"ok": True, "reloaded": True}
        return self._engine.handle(req)

    def _tick(self):
        try:
            self._bridge.poll()
            self._engine.index_plugins_step()
        except Exception as e:  # never let an error reach Live's timer
            self.log_message("GroovePilot: %r" % (e,))

    def disconnect(self):
        self._timer.stop()
        self._bridge.close()
        super(GroovePilot, self).disconnect()
