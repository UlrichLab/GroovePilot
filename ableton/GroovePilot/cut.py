"""Cutting clips and writing arrangement automation. Mixed into Engine.

Live has no split command, but a clip laid over another one trims it. So pieces
are cut in free space behind the song and then copied into place."""
import time

try:
    from .util import L, OpError, number, pick, same
except ImportError:
    from util import L, OpError, number, pick, same

EPS = 1e-3
MAX_PIECES = 128


class Cut(object):
    # ---- cutting ------------------------------------------------------------
    def _piece(self, t, c, lo, hi):
        """A copy of c reduced to [lo, hi) beats, parked behind the song."""
        n, bb = c.end_time - c.start_time, self.bar_beats()
        p = (int(max(self._last_clip_end(), self.song.last_event_time) / bb) + 2 + int(n / bb) + 1) * bb
        self._copy(n, t, c, p)
        for cover in ([p + hi] if hi < n - EPS else []) + ([p + lo - n] if lo > EPS else []):
            t.delete_clip(self._copy(n, t, c, cover))
        for x in t.arrangement_clips:
            if abs(x.start_time - p - lo) < EPS and abs(x.end_time - p - hi) < EPS:
                return x
        raise OpError(L("Live hat den Clip nicht wie erwartet gekürzt. Bitte mit Rückgängig prüfen"))

    def _rebuild(self, t, c, spans):
        """Replace clip c by the given parts of itself; nothing is lost if a step fails."""
        s = c.start_time
        parts = [(lo, hi, self._piece(t, c, lo, hi)) for lo, hi in spans]
        t.delete_clip(c)
        for lo, hi, x in parts:
            self._copy(hi - lo, t, x, s + lo)
        for _, _, x in parts:
            t.delete_clip(x)

    def op_split_clip(self, a, ids):
        at = self._beats(a["bar"]) if a.get("bar") is not None else None
        every = float(a["every_beats"]) if a.get("every_beats") is not None else None
        if every is None and at is None:
            at = self.song.current_song_time
        if every is not None and every <= 0:
            raise OpError(L("Ungültige Länge"))
        look = dict(a)
        if at is not None and a.get("tracks") and not a.get("clip") and a.get("at_bar") is None:
            look["at_bar"] = self._bar(at)
        found = self._find(look, ids, True)
        self._arrangement_only(found)
        plan = []
        for t, c in found:
            s, n = c.start_time, c.end_time - c.start_time
            if every is not None:
                cuts, x = [], every - s % every  # on the song grid, not counted from the clip start
                while x < n - EPS:
                    if x > EPS:
                        cuts.append(x)
                    x += every
            else:
                cuts = [at - s] if EPS < at - s < n - EPS else []
            if cuts:
                edges = [0.0] + cuts + [n]
                plan.append((t, c, list(zip(edges, edges[1:]))))
        if not plan:
            raise OpError(L("An dieser Stelle gibt es nichts zu schneiden"))
        if sum(len(p[2]) for p in plan) > MAX_PIECES:
            raise OpError(L("Das wären mehr als %d Teile") % MAX_PIECES)
        label = self._label(found)
        for t, c, spans in plan:
            self._rebuild(t, c, spans)
        if every is not None:
            return L("%s in %d Teile geschnitten") % (label, sum(len(p[2]) for p in plan))
        return L("%s bei Takt %g geschnitten") % (label, self._bar(at))

    def _range(self, a, ids):
        """Clips touching bars [bar, bar + bars) on the tracks, or the selected clip."""
        lo = self._beats(a.get("bar") if a.get("bar") is not None else -1)
        hi = lo + float(a.get("bars") or 1) * self.bar_beats()
        if a.get("tracks"):
            found = [(t, c) for t in self._all_tracks(self._targets(a, ids)) for c in getattr(t, "arrangement_clips", ())]
        else:
            found = self._find(a, ids, True)
            self._arrangement_only(found)
        found = [(t, c) for t, c in found if c.start_time < hi - EPS and c.end_time > lo + EPS]
        if not found:
            raise OpError(L("In diesem Bereich liegt kein Clip"))
        return lo, hi, found

    def _span(self, lo, hi):
        a, b = self._bar(lo), self._bar(hi)
        whole = abs(a - round(a)) < EPS and abs(b - round(b)) < EPS
        return L("Takt %g bis Ende Takt %g") % (a, b - 1) if whole else L("Takt %g bis %g") % (a, b)

    def _range_text(self, a, ids):
        lo, hi, found = self._range(a, ids)
        return L("%s aus %s entfernen") % (self._span(lo, hi), self._label(found))

    def op_clear_range(self, a, ids):
        lo, hi, found = self._range(a, ids)
        label = self._label(found)
        for t, c in found:
            s, n = c.start_time, c.end_time - c.start_time
            spans = [x for x in ((0.0, lo - s), (hi - s, n)) if x[1] - x[0] > EPS]
            if spans:
                self._rebuild(t, c, spans)
            else:
                t.delete_clip(c)
        return L("%s aus %s entfernt") % (self._span(lo, hi), label)

    # ---- plug-in values -----------------------------------------------------
    def _dial(self, p, target):
        """Some plug-ins only show the text of their current value. Turn the
        control step by step and read what it shows."""
        old = p.value

        def show(v):
            before = p.str_for_value(p.value)
            p.value = v
            shown = p.str_for_value(p.value)
            if shown != before:
                return number(shown)
            end = time.time() + 0.12
            while time.time() < end:  # the plug-in may update its text a moment later
                yield
                now = p.str_for_value(p.value)
                if now != shown:
                    shown = now
                    break
            return number(shown)
        ok = False
        try:
            lo, hi = p.min, p.max
            a, b = (yield from show(lo)), (yield from show(hi))
            if a is None or b is None or a == b:
                raise OpError(L("%s zeigt keine Zahl, die ich einstellen kann") % p.name)
            up = b > a
            if not min(a, b) - 1e-9 <= target <= max(a, b) + 1e-9:
                raise OpError(L("%s geht nur von %g bis %g") % (p.name, min(a, b), max(a, b)))
            best = (abs(a - target), lo) if abs(a - target) < abs(b - target) else (abs(b - target), hi)
            for _ in range(16):
                mid = (lo + hi) / 2.0
                v = yield from show(mid)
                if v is None:
                    raise OpError(L("%s zeigt keine Zahl, die ich einstellen kann") % p.name)
                best = min(best, (abs(v - target), mid))
                if best[0] <= abs(target) * 1e-4:
                    break
                if (v < target) == up:
                    lo = mid
                else:
                    hi = mid
            yield from show(best[1])
            ok = True
            return best[1]
        finally:
            if not ok:
                p.value = old

    def _raw(self, p, text):
        """Raw value for what the user said ("-6 dB", "3 kHz", "On"). May yield."""
        if p.is_quantized:
            items = list(p.value_items)
            return p.min + items.index(pick(items, text, L("Wert"), key=str))
        target = number(text)
        if target is None:
            raise OpError(L("Wert „%s“ für %s verstehe ich nicht") % (text, p.name))
        if target == float("-inf"):
            return p.min
        r = self._bisect(p, target)
        return r if r is not None else (yield from self._dial(p, target))

    # ---- automation ---------------------------------------------------------
    def _auto_param(self, t, a):
        kind = a.get("target") or "volume"
        if kind == "volume":
            return t.mixer_device.volume
        if kind == "pan":
            return t.mixer_device.panning
        if kind == "send":
            returns = list(self.song.return_tracks)
            return t.mixer_device.sends[returns.index(pick(returns, a.get("send"), "Return"))]
        if kind == "param":
            d = self._device(t, a.get("device"), a.get("chain"))
            return pick(list(d.parameters), a.get("param"), "Parameter")
        raise OpError(L("Automation-Ziel „%s“ kenne ich nicht") % kind)

    def op_automate(self, a, ids):
        """Play the range once and record the control moves, as a person would."""
        s = self.song
        if s.is_playing:
            raise OpError(L("Zum Schreiben von Automation muss die Wiedergabe gestoppt sein"))
        points = a.get("points") or []
        if len(points) < 2:
            raise OpError(L("Automation braucht mindestens zwei Punkte"))
        times = [self._beats(x["bar"]) for x in points]
        if times != sorted(times) or times[-1] - times[0] < 0.05:
            raise OpError(L("Die Punkte müssen zeitlich aufeinander folgen"))
        lanes = []
        for t in self._targets(a, ids):
            p = self._auto_param(t, a)
            if not p.is_enabled:
                raise OpError(L("%s ist gerade gesperrt") % p.name)
            before = p.value
            raws = []
            for x in points:
                if (a.get("target") or "") == "pan":
                    v = number(x["value"])
                    if v is None or abs(v) > 50:
                        raise OpError(L("Pan geht von -50 bis 50"))
                    raws.append(v / 50.0)
                else:
                    raws.append((yield from self._raw(p, x["value"])))
            p.value = before
            lanes.append((t, p, before, raws))
        if times[-1] > max(self._last_clip_end(), s.last_event_time) + 64 * self.bar_beats():
            raise OpError(L("Das liegt weit hinter dem Songende"))

        def at(raws, pos):
            if pos <= times[0]:
                return raws[0]
            for i in range(len(times) - 1, 0, -1):
                if pos >= times[i]:
                    return raws[i]
                if pos >= times[i - 1]:
                    return raws[i - 1] + (raws[i] - raws[i - 1]) * (pos - times[i - 1]) / (times[i] - times[i - 1])
            return raws[0]

        seconds = (times[-1] - times[0]) * 60.0 / s.tempo
        if seconds > 90:
            raise OpError(L("Das würde %d Sekunden dauern, bitte in kürzere Stücke teilen") % seconds)
        keep = {k: getattr(s, k) for k in ("start_time", "loop", "punch_in", "punch_out", "record_mode", "session_automation_record", "arrangement_overdub", "metronome")}
        back = s.current_song_time
        armed = [t for t in s.tracks if t.can_be_armed and t.arm]
        self._quiet = True  # recording makes its own undo step
        touched = False
        try:
            for t in armed:
                t.arm = False
            s.loop = s.punch_in = s.punch_out = s.metronome = False
            yield from self._seek(max(0.0, times[0] - 1.0))
            s.session_automation_record = True
            s.record_mode = True
            self._start()
            start = s.current_song_time
            if not (yield from self._until(lambda: s.current_song_time > start, 20)):
                raise OpError(L("Die Wiedergabe ist nicht angelaufen"))
            limit = time.time() + seconds + 15
            while True:
                pos = s.current_song_time
                if not s.is_playing:
                    raise OpError(L("Abgebrochen, die Automation ist nur teilweise geschrieben"))
                if time.time() > limit:
                    raise OpError(L("Das hat zu lange gedauert, die Automation ist nur teilweise geschrieben"))
                if pos >= times[0]:
                    for t, p, before, raws in lanes:
                        if not touched:
                            p.begin_gesture()
                        p.value = at(raws, pos)
                    touched = True
                if pos >= times[-1]:
                    break
                yield
            if a.get("after") == "back":
                yield
                for t, p, before, raws in lanes:
                    p.value = before
                yield
        finally:
            if touched:
                for t, p, before, raws in lanes:
                    p.end_gesture()
            s.stop_playing()
            for k in ("record_mode", "session_automation_record", "punch_in", "punch_out", "loop", "metronome", "arrangement_overdub", "start_time"):
                setattr(s, k, keep[k])
            for t in armed:
                t.arm = True
            self._quiet = False
        # Look at the result: a stopped Live shows the automated value at the playhead.
        yield from self._until(lambda: not s.is_playing)
        wrong = []
        for i in range(1, len(times)):
            if times[i] - times[i - 1] < 0.5:
                continue
            mid = (times[i] + times[i - 1]) / 2.0
            yield from self._seek(mid)
            for t, p, before, raws in lanes:
                want = at(raws, mid)
                room = max(0.03 * (p.max - p.min), 0.12 * abs(raws[i] - raws[i - 1]))
                if not (yield from self._until(lambda: abs(p.value - want) <= room, 0.4)):
                    wrong.append(L("%s bei Takt %g: %s statt %s") % (t.name, self._bar(mid), p.str_for_value(p.value), p.str_for_value(want)))
        yield from self._seek(back)
        if wrong:
            raise OpError(L("Die Kontrolle passt nicht (%s). Bitte ansehen oder rückgängig machen") % "; ".join(wrong[:3]))
        return L("%s: %s automatisiert, Takt %g bis %g") % (self._names([x[0] for x in lanes]), lanes[0][1].name, self._bar(times[0]), self._bar(times[-1]))
