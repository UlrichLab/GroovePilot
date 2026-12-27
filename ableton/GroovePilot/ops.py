"""Everything GroovePilot can do in Live. Track ids: "0","1".. tracks, "R0".. returns,
"M" main, "N0".. tracks created earlier in the same request."""
import hashlib
import importlib
import inspect
import math
import re
import time

try:
    from .arrange import Arrange
    from .cut import Cut
    from . import loopsong, music
    from .util import L, OpError, clips_of, bisect, norm, number, pick, speak
except ImportError:  # tests load the files directly
    from arrange import Arrange
    from cut import Cut
    import loopsong
    import music
    from util import L, OpError, clips_of, bisect, norm, number, pick, speak

importlib.reload(music)  # the running surface reloads this file, not those
importlib.reload(loopsong)

COLORS = {
    "red": 0xFF3636, "orange": 0xFFA529, "yellow": 0xFFF034, "green": 0x1AFF2F,
    "lime": 0xBFFB00, "turquoise": 0x00BFAF, "cyan": 0x19E9FF, "blue": 0x5480E4,
    "purple": 0x886CE4, "magenta": 0xE553A0, "pink": 0xFF94A6, "brown": 0xA34B2D,
    "white": 0xFFFFFF, "grey": 0xA9A9A9, "black": 0x3C3C3C,
}
GRIDS = {"1/4": 1, "1/8": 2, "1/8T": 3, "1/16": 5, "1/16T": 6, "1/32": 8}
DESTRUCTIVE = ("delete_track", "remove_device", "delete_clip", "clear_range", "delete_scene")


class Engine(music.Music, Cut, Arrange, loopsong.LoopSong):
    def __init__(self, get_song, app):
        self._get_song = get_song
        self._app = app
        self._plugins = {}
        self._crawl = self._crawl_plugins()
        self._quiet = False
        self._library, self._lib_crawl = [], self._crawl_library()

    def adopt(self, old):
        """Keep the finished plug-in list after a reload."""
        if old._crawl is None and old._plugins:
            self._plugins, self._crawl = old._plugins, None
        if getattr(old, "_lib_crawl", 0) is None:
            self._library, self._lib_crawl = old._library, None
        self._hits, self._at = getattr(old, "_hits", None), getattr(old, "_at", -1)

    @property
    def song(self):
        return self._get_song()

    # ---- plug-in index, a few milliseconds per tick -------------------------
    def _crawl_plugins(self):
        stack = [self._app.browser.plugins]
        while stack:
            for child in stack.pop().children:
                if child.is_loadable:
                    self._plugins.setdefault(child.name, child)
                elif child.is_folder:
                    stack.append(child)
                yield

    def index_plugins_step(self, budget=0.003):
        which = "_crawl" if self._crawl is not None else "_lib_crawl"  # plug-ins first, then the sounds
        crawl = getattr(self, which)
        if crawl is None:
            return
        end = time.time() + budget
        try:
            while time.time() < end:
                next(crawl)
        except StopIteration:
            setattr(self, which, None)
        except Exception:
            setattr(self, which, None)
            raise

    # ---- reading ------------------------------------------------------------
    def tracks(self):
        s = self.song
        out = {str(i): t for i, t in enumerate(s.tracks)}
        out.update({"R%d" % i: t for i, t in enumerate(s.return_tracks)})
        out["M"] = s.master_track
        return out

    def fingerprint(self):
        raw = "\n".join("%s=%s" % (k, t.name) for k, t in self.tracks().items())
        return hashlib.sha1(raw.encode("utf-8")).hexdigest()[:12]

    def state(self, params_for=()):
        s = self.song
        ids = self.tracks()
        out = []
        for k, t in ids.items():
            vol = t.mixer_device.volume
            d = {"id": k, "name": t.name, "db": vol.str_for_value(vol.value),
                 "pan": int(round(t.mixer_device.panning.value * 50)),
                 "devices": [x.name for x in t.devices]}
            if k != "M":
                d["mute"], d["solo"] = bool(t.mute), bool(t.solo)
            if k.isdigit():
                d["kind"] = "group" if t.is_foldable else "midi" if t.has_midi_input else "audio"
                if t.can_be_armed:
                    d["arm"] = bool(t.arm)
                    d["monitor"] = ("in", "auto", "off")[t.current_monitoring_state]
                if t.group_track is not None:
                    d["group"] = next((i for i, g in ids.items() if g == t.group_track), None)
            if k in params_for:
                d["params"] = {x.name: ["%s=%s" % (p.name, p.str_for_value(p.value)) for p in list(x.parameters)[:90]]
                               for x in list(t.devices)[:8]}
                racks = self.rack_text(t)
                if racks:
                    d["racks"] = racks
                if k.isdigit():
                    d["clips"] = self.clip_list(t)
                    d["session_clips"] = self.slot_list(t)
                    if d["kind"] == "midi":
                        midi = [c for c in clips_of(t) + [x.clip for x in t.clip_slots if x.has_clip] if not c.is_audio_clip][:3]
                        d["notes"] = [{"clip": c.name, "bar": self._bar(c.start_time) if c.is_arrangement_clip else None, "notes": self.note_text(c)} for c in midi]
            out.append(d)
        clip = s.view.detail_clip
        sel = s.view.selected_track
        return {"ok": True, "fingerprint": self.fingerprint(), "tracks": out,
                "selected_track": next((k for k, t in ids.items() if t == sel), None),
                "selected_clip": self._clip_info(clip) if clip else None,
                "view": self._app.view.focused_document_view,
                "scenes": self.scene_list(), "scale": "%s %s" % (music.NAMES[s.root_note], s.scale_name) if s.scale_mode else None,
                "tempo": s.tempo, "playing": bool(s.is_playing), "metronome": bool(s.metronome),
                "signature": "%d/%d" % (s.signature_numerator, s.signature_denominator),
                "bar": int(s.current_song_time // self.bar_beats()) + 1,
                "loop": {"on": bool(s.loop), "bar": self._bar(s.loop_start), "bars": round(s.loop_length / self.bar_beats(), 3)},
                "song_end_bar": int(-(-(self._last_clip_end() - 1e-6) // self.bar_beats())) + 1,
                "grooves": [g.name for g in list(s.groove_pool.grooves)[:40]],
                "punch_in": bool(s.punch_in), "punch_out": bool(s.punch_out),
                "locators": [{"name": c.name, "bar": self._bar(c.time)} for c in sorted(s.cue_points, key=lambda c: c.time)]}

    def _last_clip_end(self):
        return max([c.end_time for t in self.song.tracks for c in clips_of(t)] or [0.0])

    def _clip_info(self, c):
        d = {"name": c.name, "track": self._owner(c).name, "kind": "audio" if c.is_audio_clip else "midi", "arrangement": bool(c.is_arrangement_clip)}
        if c.is_arrangement_clip:
            d["bar"], d["end_bar"] = self._bar(c.start_time), self._bar(c.end_time)
        return d

    def bar_beats(self):
        return self.song.signature_numerator * 4.0 / self.song.signature_denominator

    # ---- requests -----------------------------------------------------------
    def handle(self, req):
        speak(req.get("lang"))
        cmd = req.get("cmd")
        if cmd == "ping":
            return {"ok": True, "version": 1}
        if cmd == "state":
            return self.state(req.get("params_for") or ())
        if cmd == "clips":  # read-only detail, used by the live tests
            t = self.tracks()[req["track"]]
            return {"ok": True, "clips": [{"bar": self._bar(c.start_time), "end_bar": self._bar(c.end_time), "from": round(c.start_marker, 3), "loop": [round(c.loop_start, 3), round(c.loop_end, 3)],
                    "looping": bool(c.looping), "audio": bool(c.is_audio_clip), "warp": bool(c.is_audio_clip and c.warping)} for c in clips_of(t)]}
        if cmd == "material":  # read-only: what a loop consists of
            return self.material()
        if cmd == "describe":  # read-only: every control of the devices on a track
            out = {}
            for d in self.tracks()[req["track"]].devices:
                out[d.name] = [p.name + (" [%s]" % "|".join(str(x) for x in p.value_items) if p.is_quantized else
                                         " (%s .. %s, default %s)" % tuple(p.str_for_value(v) for v in (p.min, p.max, p.value))) for p in d.parameters]
            return {"ok": True, "devices": out}
        if cmd == "plugins":
            return {"ok": True, "plugins": sorted(self._plugins), "complete": self._crawl is None}
        if cmd == "meters":  # read-only, raw values for calibration
            return {"ok": True, "meters": {k: getattr(t, "output_meter_left", None) for k, t in self.tracks().items() if t.has_audio_output}}
        if cmd == "inputs":  # read-only, used by the live tests: source, channel, and which of the offered channels it is
            return {"ok": True, "inputs": {k: [t.input_routing_type.display_name, t.input_routing_channel.display_name, [i for i, c in enumerate(t.available_input_routing_channels) if c == t.input_routing_channel]] for k, t in self.tracks().items() if getattr(t, "can_be_armed", False)}}
        if cmd == "notes":  # read-only, used by the live tests
            t = self.tracks()[req["track"]]
            return {"ok": True, "arrangement": [self.note_text(c, 400) for c in clips_of(t) if not c.is_audio_clip], "session": {i + 1: self.note_text(x.clip, 400) for i, x in enumerate(t.clip_slots) if x.has_clip and not x.clip.is_audio_clip}}
        if cmd == "finds":
            return {"ok": True, "finds": [[n, k, p_, str(getattr(i, "uri", ""))] for n, k, p_, i in self._search(req["name"], req.get("kind"))[:4]]}
        if cmd == "library":
            kinds = [k for _, k, _, _ in self._library]
            return {"ok": True, "complete": self._lib_crawl is None, "reading": getattr(self, "_reading", ""), "count": {k: kinds.count(k) for k in set(kinds)}}
        if cmd == "run":
            return self.run(req)
        return {"ok": False, "error": L("Unbekannter Befehl")}

    def _describe(self, actions, ids):
        """What would be deleted, in words. Also used to check that a later "yes" still means the same."""
        out = []
        for a in actions:
            if a.get("op") == "delete_track":
                out.append(L("Spur %s löschen") % self._names(self._targets(a, ids)))
            elif a.get("op") == "remove_device":
                out.append(L("%s von %s entfernen") % (a.get("device"), self._names(self._targets(a, ids))))
            elif a.get("op") == "delete_scene":
                out.append(L("%s löschen") % self._scene_text(self._scene_index(a.get("name") if a.get("scene") is None else a["scene"])))
            elif a.get("op") == "clear_range":
                out.append(self._range_text(a, ids))
            elif a.get("op") == "delete_clip":
                found = self._find(a, ids, bool(a.get("tracks")))
                spots = [self._bar(c.start_time) for _, c in found if c.is_arrangement_clip][:6]
                out.append(L("%s löschen%s") % (self._label(found), L(" (Takt %s)") % ", ".join("%g" % x for x in spots) if spots else ""))
        return L("Wirklich %s?") % ", ".join(out)

    def run(self, req):
        """Returns a result, or a generator the bridge drives until it is done."""
        actions = req.get("actions") or []
        if req.get("fingerprint") and req["fingerprint"] != self.fingerprint():
            return {"ok": False, "done": [], "error": L("Die Spuren haben sich inzwischen geändert. Bitte noch einmal sagen.")}
        ops = [a.get("op") for a in actions]
        ids = self.tracks()  # resolved once, so created/deleted tracks don't shift ids
        if any(o in DESTRUCTIVE for o in ops):
            try:
                question = self._describe(actions, ids)
            except OpError as e:
                return {"ok": False, "done": [], "error": str(e)}
            if req.get("confirmed") != question:
                if req.get("confirmed"):
                    return {"ok": False, "done": [], "error": L("Die Auswahl hat sich inzwischen geändert, ich habe nichts gelöscht.")}
                return {"ok": False, "done": [], "needs_confirmation": True, "error": question}
        if ops in (["undo"], ["redo"]):
            if not getattr(self.song, "can_" + ops[0]):
                return {"ok": False, "done": [], "error": L("Es gibt keinen passenden Schritt.")}
            getattr(self.song, ops[0])()
            return {"ok": True, "done": [L("Rückgängig gemacht") if ops[0] == "undo" else L("Wiederhergestellt")]}
        return self._job(actions, ids)

    def _job(self, actions, ids):
        done, step, self._group, self._window = [], True, None, []
        self.song.begin_undo_step()
        try:
            for a in actions:
                fn = getattr(self, "op_" + str(a.get("op")), None)
                if fn is None:
                    raise OpError(L("Unbekannte Aktion '%s'") % a.get("op"))
                r = fn(a, ids)
                if inspect.isgenerator(r):
                    while True:
                        try:
                            next(r)
                        except StopIteration as stop:
                            r = stop.value
                            break
                        if step:  # never leave an undo step open while Live runs
                            self.song.end_undo_step()
                            step = False
                        yield
                        if not self._quiet:
                            self.song.begin_undo_step()
                            step = True
                done.append(r)
        except Exception as e:
            return {"ok": False, "done": done, "failed_index": len(done), "error": self._german(e),
                    "fingerprint": self.fingerprint()}
        finally:
            if step:
                self.song.end_undo_step()
        r = {"ok": True, "done": done}
        if self._group:
            r["group"] = self._group_info(*self._group)
        if self._window:
            seen = list(self.song.visible_tracks)
            r["window"] = [dict(x, titles=[t.name for t in seen], rows=[seen.index(t) for t in x["rows"] if t in seen]) for x in self._window]
        return r

    def _group_info(self, ts, name):
        """What the app needs to select the tracks in Live's window: their rows among the visible tracks."""
        for t in ts:  # a folded group hides its tracks
            up = t.group_track
            while up is not None:
                up.fold_state = 0
                up = up.group_track
        ids, seen = self.tracks(), list(self.song.visible_tracks)
        return {"name": name, "ids": [next(k for k, x in ids.items() if x == t) for t in ts], "titles": [x.name for x in seen],
                "rows": [seen.index(t) for t in ts], "fingerprint": self.fingerprint()}

    @staticmethod
    def _german(e):
        text = str(e) or repr(e)
        if "behind the Songlength" in text:
            return L("Das liegt hinter dem Ende des Songs, dorthin lässt Live mich nicht springen.")
        return text

    # ---- helpers ------------------------------------------------------------
    def _targets(self, a, ids):
        want = a.get("tracks") or []
        if not want:
            raise OpError(L("Keine Spur angegeben"))
        out = []
        for w in want:
            t = ids.get(str(w))
            if t is None:  # a name instead of an id: only if exactly one track is called that
                named = [x for x in ids.values() if norm(x.name) == norm(w)]
                if len(named) != 1 or not norm(w):
                    raise OpError(L("Spur '%s' gibt es nicht") % w)
                t = named[0]
            out.append(t)
        return out

    @staticmethod
    def _names(ts):
        return ", ".join(t.name for t in ts)

    @staticmethod
    def _set_db(param, a):
        if a.get("db") is not None:
            target = float(a["db"])
        elif a.get("change_db") is not None:
            now = number(param.str_for_value(param.value))
            if now == -math.inf:
                raise OpError(L("%s steht auf -inf dB, bitte einen festen Wert nennen") % param.name)
            target = now + float(a["change_db"])
        else:
            raise OpError(L("dB-Wert fehlt"))
        top = number(param.str_for_value(param.max))
        if target > top:
            raise OpError(L("%.1f dB geht nicht, Maximum ist %.1f dB") % (target, top))
        param.value = param.min if target <= -69 else bisect(param.str_for_value, param.min, param.max, target)
        return param.str_for_value(param.value)

    def _each(self, ts, fn):
        return ", ".join("%s: %s" % (t.name, fn(t)) for t in ts)

    # ---- mixer --------------------------------------------------------------
    def _flag(self, a, ids, attr, on, word):
        ts = self._targets(a, ids)
        for t in ts:
            if t == self.song.master_track:
                raise OpError(L("Der Main-Kanal kann das nicht"))
            if attr == "arm" and not t.can_be_armed:
                raise OpError(L("%s kann nicht scharf geschaltet werden") % t.name)
            setattr(t, attr, on)
        return "%s: %s" % (self._names(ts), word)

    def op_mute(self, a, ids): return self._flag(a, ids, "mute", True, L("stumm"))
    def op_unmute(self, a, ids): return self._flag(a, ids, "mute", False, L("nicht mehr stumm"))
    def op_solo(self, a, ids): return self._flag(a, ids, "solo", True, L("Solo an"))
    def op_arm(self, a, ids): return self._flag(a, ids, "arm", True, L("scharf"))
    def op_disarm(self, a, ids): return self._flag(a, ids, "arm", False, L("nicht mehr scharf"))

    def op_unsolo(self, a, ids):
        if a.get("tracks"):
            return self._flag(a, ids, "solo", False, L("Solo aus"))
        for t in list(self.song.tracks) + list(self.song.return_tracks):
            t.solo = False
        return L("Alle Solos aus")

    def op_volume(self, a, ids):
        return self._each(self._targets(a, ids), lambda t: self._set_db(t.mixer_device.volume, a))

    def op_pan(self, a, ids):
        p = max(-50, min(50, float(a["number"]))) if a.get("number") is not None else None
        if p is None:
            raise OpError(L("Pan-Wert fehlt"))

        def go(t):
            t.mixer_device.panning.value = p / 50.0
            return L("Mitte") if p == 0 else "%d %s" % (abs(p), L("links") if p < 0 else L("rechts"))
        return self._each(self._targets(a, ids), go)

    def op_send(self, a, ids):
        returns = list(self.song.return_tracks)
        r = returns.index(pick(returns, a.get("send"), "Return"))

        def go(t):
            if t == self.song.master_track:
                raise OpError(L("Der Main-Kanal hat keine Sends"))
            return "Send %s %s" % (returns[r].name, self._set_db(t.mixer_device.sends[r], a))
        return self._each(self._targets(a, ids), go)

    def op_route(self, a, ids):
        attr = {"input": "input_routing", "output": "output_routing"}.get(a.get("direction") or "output")
        if not attr:
            raise OpError(L("Richtung muss input oder output sein"))

        def go(t):
            opts = list(getattr(t, "available_%s_types" % attr))
            o = pick(opts, a.get("name"), L("Routing-Ziel"), key=lambda x: x.display_name)
            setattr(t, attr + "_type", o)
            bus = [x for x in self.song.tracks if x.name == o.display_name and x.can_be_armed and x != t] if attr[0] == "o" else []
            if len(bus) == 1 and bus[0].current_monitoring_state != 0:
                bus[0].current_monitoring_state = 0  # otherwise the bus stays silent
                return L("Ausgang %s (dort Monitoring In)") % o.display_name
            return "%s %s" % (L("Eingang") if attr[0] == "i" else L("Ausgang"), o.display_name)
        return self._each(self._targets(a, ids), go)

    # ---- tracks -------------------------------------------------------------
    def op_rename(self, a, ids):
        ts = self._targets(a, ids)
        if not a.get("name") or len(ts) != 1:
            raise OpError(L("Umbenennen braucht genau eine Spur und einen Namen"))
        old, ts[0].name = ts[0].name, a["name"]
        return L("%s heißt jetzt %s") % (old, a["name"])

    def _color(self, a):
        c = str(a.get("color") or "").lower()
        if c in COLORS:
            return COLORS[c]
        if re.match(r"^#[0-9a-f]{6}$", c):
            return int(c[1:], 16)
        raise OpError(L("Farbe '%s' kenne ich nicht") % c)

    def op_color(self, a, ids):
        c, ts = self._color(a), self._targets(a, ids)
        for t in ts:
            t.color = c
        return L("%s: neue Farbe") % self._names(ts)

    def op_create_track(self, a, ids):
        kind = a.get("kind") or "audio"
        make = {"audio": self.song.create_audio_track, "midi": self.song.create_midi_track}.get(kind)
        if make is None and kind != "return":
            raise OpError(L("Spurart '%s' kenne ich nicht") % kind)
        t = make(-1) if make else self.song.create_return_track()
        if t is None:
            t = self.song.return_tracks[-1] if kind == "return" else self.song.tracks[-1]
        if a.get("name"):
            t.name = a["name"]
        if a.get("color"):
            t.color = self._color(a)
        ids["N%d" % sum(1 for k in ids if k.startswith("N"))] = t
        return L("Spur %s angelegt") % t.name

    def op_duplicate_track(self, a, ids):
        ts = self._targets(a, ids)
        for t in ts:
            i = self._index(t)
            self.song.duplicate_track(i)
        return L("%s dupliziert") % self._names(ts)

    def _index(self, t):
        for i, x in enumerate(self.song.tracks):
            if x == t:
                return i
        raise OpError(L("%s ist keine normale Spur") % t.name)

    def op_delete_track(self, a, ids):
        ts = self._targets(a, ids)
        idx, names = [self._index(t) for t in ts], self._names(ts)
        for i in sorted(set(idx), reverse=True):
            self.song.delete_track(i)
        return L("%s gelöscht") % names

    def op_select_track(self, a, ids):
        t = self._targets(a, ids)[0]
        self.song.view.selected_track = t
        return L("%s ausgewählt") % t.name

    # ---- devices ------------------------------------------------------------
    def op_insert_device(self, a, ids):
        name = a.get("device") or ""

        def go(t):
            if a.get("chain"):
                c = self._chain(t, a["chain"], a.get("name"))[0]
                n = len(c.devices)
                try:
                    c.insert_device(name)
                except Exception:
                    pass
                if len(c.devices) <= n:
                    raise OpError(L("In eine Kette kann ich nur Lives eigene Geräte einsetzen, „%s“ ging nicht") % name)
                return L("%s in %s eingefügt") % (name, c.name)
            before = len(t.devices)
            if hasattr(t, "insert_device"):
                try:
                    t.insert_device(name)
                except Exception:
                    pass
                if len(t.devices) > before:
                    return L("%s eingefügt") % name
            if not self._plugins and self._crawl is not None:
                raise OpError(L("Die Plug-in-Liste wird noch gelesen, bitte gleich noch einmal"))
            item = self._plugins[pick(sorted(self._plugins), name, L("Gerät"), key=lambda n: n)]
            self.song.view.selected_track = t
            self._app.browser.load_item(item)
            return L("%s eingefügt") % item.name if len(t.devices) > before else L("%s wird geladen") % item.name
        return self._each(self._targets(a, ids), go)

    def op_param(self, a, ids):
        out = []
        for t in self._targets(a, ids):
            d = self._device(t, a.get("device"), a.get("chain"))
            ps = list(d.parameters)
            if len(ps) <= 1:
                raise OpError(L("%s zeigt Live keine Regler. Klick am Gerät einmal auf „Configure“ und bewege die gewünschten Regler") % d.name)
            p = pick(ps, a.get("param"), "Parameter")
            if p.name.endswith(" B") and getattr(d, "global_mode", None) == 0:
                raise OpError(L("%s wirkt im Stereo-Modus nicht, hörbar sind nur die Regler mit A") % p.name)
            yield from self._set_param(p, a)
            out.append("%s: %s %s = %s" % (t.name, d.name, p.name, p.str_for_value(p.value)))
        return ", ".join(out)

    def op_sidechain(self, a, ids):
        out = []
        for t in self._targets(a, ids):
            d = pick(list(t.devices), a.get("device") or "Compressor", L("Gerät"))
            if not hasattr(d, "available_input_routing_types"):
                raise OpError(L("Bei %s lässt Live die Sidechain-Quelle nur von Hand wählen") % d.name)
            if a.get("on") is not False:
                d.input_routing_type = pick(list(d.available_input_routing_types), a.get("name"), L("Sidechain-Quelle"), key=lambda r: r.display_name)
            sw = [p for p in d.parameters if p.name == "S/C On"]
            if sw:
                sw[0].value = 0 if a.get("on") is False else 1
            out.append("%s: %s Sidechain %s" % (t.name, d.name, L("aus") if a.get("on") is False else L("von ") + d.input_routing_type.display_name))
        return ", ".join(out)

    @staticmethod
    def _bisect(p, target):
        return bisect(p.str_for_value, p.min, p.max, target)

    def _set_param(self, p, a):
        if not p.is_enabled:
            raise OpError(L("%s ist gerade gesperrt, z. B. durch ein Makro") % p.name)
        value, change = a.get("value"), a.get("change")
        if change is None:
            if value is None:
                raise OpError(L("Wert für %s fehlt") % p.name)
            p.value = yield from self._raw(p, value)
            return
        delta, now = number(change), number(p.str_for_value(p.value))
        if p.is_quantized or delta is None or now is None:
            raise OpError(L("%s lässt sich nicht relativ ändern") % p.name)
        target = now * (1 + delta / 100.0) if a.get("relative_percent") else now + delta
        raw = self._bisect(p, target)
        p.value = raw if raw is not None else (yield from self._dial(p, target))

    def op_device_on(self, a, ids): return self._power(a, ids, True)
    def op_device_off(self, a, ids): return self._power(a, ids, False)

    def _power(self, a, ids, on):
        def go(t):
            d = self._device(t, a.get("device"), a.get("chain"))
            d.parameters[0].value = 1.0 if on else 0.0
            return "%s %s" % (d.name, L("an") if on else L("aus"))
        return self._each(self._targets(a, ids), go)

    def op_remove_device(self, a, ids):
        def go(t):
            ds = list(t.devices)
            d = pick(ds, a.get("device"), L("Gerät"))
            name = d.name
            t.delete_device(ds.index(d))
            return L("%s entfernt") % name
        return self._each(self._targets(a, ids), go)

    # ---- transport ----------------------------------------------------------
    def op_stop(self, a, ids):
        self.song.stop_playing()
        return L("Gestoppt")

    def op_goto(self, a, ids):
        if a.get("name"):
            c = pick(list(self.song.cue_points), a["name"], "Marker")
            c.jump()
            return L("Bei Marker %s") % c.name
        if a.get("bar") is None:
            raise OpError(L("Takt fehlt"))
        yield from self._seek(self._beats(a["bar"]))
        return L("Bei Takt %g") % a["bar"]

    def _set_loop_range(self, bar, bars):
        start, length = self._beats(bar), float(bars) * self.bar_beats()
        if length <= 0:
            raise OpError(L("Ungültiger Loop-Bereich"))
        self.song.loop_length = length
        self.song.loop_start = start

    def op_loop(self, a, ids):
        if a.get("bar") is not None:
            self._set_loop_range(a["bar"], a.get("bars") or 4)
        self.song.loop = a.get("on") is not False
        if not self.song.loop:
            return L("Loop aus")
        bb = self.bar_beats()
        first = self.song.loop_start / bb + 1
        return L("Loop Takt %g bis Ende Takt %g") % (first, first + self.song.loop_length / bb - 1)

    def op_metronome(self, a, ids):
        self.song.metronome = a.get("on") is not False
        return L("Metronom %s") % (L("an") if self.song.metronome else L("aus"))

    def op_tempo(self, a, ids):
        bpm = float(a.get("number") or 0)
        if not 20 <= bpm <= 999:
            raise OpError(L("Tempo muss zwischen 20 und 999 liegen"))
        self.song.tempo = bpm
        return "Tempo %g BPM" % bpm

    # ---- clips: selected clip, or every clip on the given tracks ------------
    def _clips(self, a, ids):
        return [c for _, c in self._find(a, ids)]

    def op_quantize(self, a, ids):
        grid = a.get("grid") or "1/16"
        if grid not in GRIDS:
            raise OpError(L("Raster '%s' kenne ich nicht") % grid)
        amount = float(a["number"]) if a.get("number") is not None else 100.0
        cs = self._clips(a, ids)
        for c in cs:
            c.quantize(GRIDS[grid], max(0.0, min(1.0, amount / 100.0)))
        return L("%d Clip(s) auf %s quantisiert (%d %%)") % (len(cs), grid, amount)

    def op_transpose(self, a, ids):
        n = int(a.get("number") or 0)
        cs = self._clips(a, ids)
        for c in cs:
            if c.is_audio_clip:
                if not -48 <= c.pitch_coarse + n <= 48:
                    raise OpError(L("Transponierung außerhalb des Bereichs"))
                c.pitch_coarse += n
            else:
                notes = c.get_all_notes_extended()
                if any(not 0 <= x.pitch + n <= 127 for x in notes):
                    raise OpError(L("Noten würden den MIDI-Bereich verlassen"))
                for x in notes:
                    x.pitch += n
                c.apply_note_modifications(notes)
        return L("%d Clip(s) um %+d Halbtöne transponiert") % (len(cs), n)

    def op_clip_gain(self, a, ids):
        cs = [c for c in self._clips(a, ids) if c.is_audio_clip]
        if not cs:
            raise OpError(L("Clip-Gain gibt es nur bei Audio-Clips"))
        for c in cs:
            old = c.gain
            now = number(c.gain_display_string)
            target = float(a["db"]) if a.get("db") is not None else now + float(a.get("change_db") or 0)

            def show(v, c=c):
                c.gain = v
                return c.gain_display_string
            try:
                c.gain = bisect(show, 0.0, 1.0, target)
            except Exception:
                c.gain = old
                raise
        return L("Clip-Gain: ") + ", ".join(c.gain_display_string for c in cs[:6])
