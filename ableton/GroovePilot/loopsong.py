"""A loop on several tracks becomes a song. Mixed into Engine.

The app decides which element plays where; this only copies. Everything lands
in free space, the loop itself is never touched. As in cut.py, a clip is
trimmed by laying another one over its end and deleting that again."""
try:
    from .util import L, OpError, clips_of, same
except ImportError:
    from util import L, OpError, clips_of, same

EPS = 1e-3
MAX_COPIES = 3000


class LoopSong(object):
    def material(self):
        """What lies on every normal track, in short: clips with their places, and how the notes look. Read-only."""
        out, bb = [], self.bar_beats()
        for k, t in self.tracks().items():
            if not k.isdigit() or t.is_foldable:
                continue
            arr = [c for c in clips_of(t) if not c.muted]
            slots = [(i, s.clip) for i, s in enumerate(t.clip_slots) if s.has_clip]
            d = {"id": k, "name": t.name, "drums": bool(t.has_midi_input and self._drum_rack(t)),
                 "clips": [{"name": c.name, "bar": self._bar(c.start_time), "end_bar": self._bar(c.end_time)} for c in arr],
                 "slots": [{"scene": i + 1, "name": c.name, "playing": bool(c.is_playing), "warp": bool(not c.is_audio_clip or c.warping),
                            "bars": round(c.length / bb, 3) if not c.is_audio_clip or c.warping else 0} for i, c in slots]}
            midi = [c for c in arr + [c for _, c in slots] if not c.is_audio_clip]
            if midi:
                ns = midi[0].get_all_notes_extended()
                if ns:
                    d["pitch"] = sorted(n.pitch for n in ns)[len(ns) // 2]
                    d["voices"] = round(len(ns) / float(len(set(round(n.start_time, 1) for n in ns))), 2)
            out.append(d)
        return {"ok": True, "tracks": out}

    def op_arrange_loop(self, a, ids):
        """scene, or bar and bars: the loop. at_bar and song_bars: the free place. parts: [{track, spans: [[from, bars, phase]]}],
        from in bars after at_bar, phase in bars into the loop."""
        bb, start = self.bar_beats(), self._beats(a["at_bar"])
        end = start + float(a["song_bars"]) * bb
        scene = self._scene_index(a["scene"]) if a.get("scene") is not None else None
        lo = self._beats(a["bar"]) if scene is None else 0.0
        size = float(a["bars"]) * bb
        jobs = []
        for p in a.get("parts") or []:
            t = self._targets({"tracks": [p["track"]]}, ids)[0]
            if scene is not None:
                c = t.clip_slots[scene].clip if scene < len(t.clip_slots) and t.clip_slots[scene].has_clip else None
                src = [(c, 0.0, c.length)] if c is not None else []
                if c is not None and c.is_audio_clip and not c.warping:
                    raise OpError(L("Schalt bei „%s“ auf %s zuerst Warp ein") % (c.name, t.name))
            else:
                src = [(c, c.start_time - lo, c.end_time - c.start_time) for c in clips_of(t) if not c.muted and c.start_time < lo + size - EPS and c.end_time > lo + EPS]
            if not src:
                raise OpError(L("Auf %s finde ich den Loop nicht mehr") % t.name)
            self._check_free(t, start, end, [], {})
            jobs.append((t, src, [[float(x) * bb for x in s] for s in p["spans"]]))
        if not jobs:
            raise OpError(L("Keine Spur angegeben"))
        if sum(n / min(m for _, _, m in src) for _, src, spans in jobs for _, n, _ in spans) > MAX_COPIES:
            raise OpError(L("Das wären zu viele Clips. Nimm einen längeren Loop oder weniger Takte"))
        old = [(t, clips_of(t)) for t, _, _ in jobs]
        park = (int(max(end, self._last_clip_end(), self.song.last_event_time) / bb) + 4) * bb
        try:
            made = 0
            for t, src, spans in jobs:
                made += yield from self._lay(t, src, size if scene is None else None, start, spans, park)
        except Exception:
            for t, before in old:  # leave nothing half done
                for c in clips_of(t):
                    if not any(same(c, b) for b in before):
                        t.delete_clip(c)
            raise
        return L("Arrangement ab Takt %g: %d Clips auf %d Spuren, %g Takte") % (self._bar(start), made, len(jobs), (end - start) / bb)

    def _lay(self, t, src, size, start, spans, park):
        """Fill the spans of one track from left to right with its part of the loop."""
        parked, cache = [], {}

        def keep(c, n, a, b):
            """A copy of [a, b) of clip c, parked behind the song."""
            p = park + (max(x.end_time for x in parked) - park if parked else 0.0) + n + self.bar_beats()
            new = self._copy(n, t, c, p)
            if b < n - EPS:
                t.delete_clip(self._copy(n, t, c, p + b))
            if a > EPS:
                t.delete_clip(self._copy(n, t, c, p + a - n))
            for x in clips_of(t):
                if abs(x.start_time - p - a) < EPS and abs(x.end_time - p - b) < EPS:
                    parked.append(x)
                    return x
            raise OpError(L("Live hat den Clip nicht wie erwartet gekürzt. Bitte mit Rückgängig prüfen"))

        def piece(i, a, b):
            c, _, n = src[i]
            if a <= EPS and b >= n - EPS:
                return c
            key = (i, round(a, 3), round(b, 3))
            if key not in cache:
                cache[key] = keep(c, n, a, b)
            return cache[key]
        made = 0
        for at, length, phase in spans:
            s, e = start + at, start + at + length
            for i, (c, off, n) in enumerate(src):
                turn = size if size is not None else n  # a session clip repeats by itself
                # only what lies inside the loop counts, a longer clip is cut at its borders
                a, b = max(0.0, -off), min(n, turn - off)
                k = 0
                while s - phase % turn + k * turn < e - EPS:
                    zero = s - phase % turn + k * turn + off
                    lo, hi = max(a, s - zero), min(b, e - zero)
                    if hi - lo > EPS:
                        self._copy(hi - lo, t, piece(i, lo, hi), zero + lo)
                        made += 1
                        if made % 40 == 0:
                            yield
                    k += 1
        for x in parked:
            t.delete_clip(x)
        yield
        return made
