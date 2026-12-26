"""Clip editing, markers and recording. Mixed into Engine.

An op may be a generator: it yields while it waits for Live to catch up (for
example after moving the playhead) and returns its result text."""
import time

try:
    from .util import L, OpError, pick, same
except ImportError:
    from util import L, OpError, pick, same

WARP = {"beats": 0, "tones": 1, "texture": 2, "repitch": 3, "complex": 4, "complex_pro": 6}
RECORD_GRIDS = {"off": 0, "1/4": 1, "1/8": 2, "1/8T": 3, "1/16": 5, "1/16T": 6, "1/32": 8}
MONITOR = {"in": 0, "auto": 1, "off": 2}
MAX_CLIPS = 300
EPS = 1e-3


class Arrange(object):
    # ---- finding clips ------------------------------------------------------
    def _expand(self, t):
        """A group stands for the tracks inside it."""
        if not getattr(t, "is_foldable", False):
            return [t]
        out = []
        for c in self.song.tracks:
            if c.group_track is not None and same(c.group_track, t):
                out += self._expand(c)
        return out

    def _all_tracks(self, ts):
        out = []
        for t in ts:
            out += [x for x in self._expand(t) if not any(same(x, y) for y in out)]
        return out

    def _bar(self, beats):
        return round(beats / self.bar_beats() + 1, 3)

    def _beats(self, bar):
        b = (float(bar) - 1) * self.bar_beats()
        if b < 0:
            raise OpError(L("Takt %g gibt es nicht") % float(bar))
        return b

    def _find(self, a, ids, arrangement=False):
        """[(track, clip)]: the selected clip, or the clips on `tracks`, narrowed
        by `clip` (name) and `at_bar` (the clip there; with `bars`, all starting in that range)."""
        filtered = a.get("clip") or a.get("at_bar") is not None
        if not a.get("tracks"):
            if filtered:
                raise OpError(L("Bitte die Spur dazu nennen"))
            c = self.song.view.detail_clip
            if c is None:
                raise OpError(L("Es ist kein Clip ausgewählt"))
            return [(self._owner(c), c)]
        found = []
        for t in self._all_tracks(self._targets(a, ids)):
            found += [(t, c) for c in getattr(t, "arrangement_clips", ())]
            if not arrangement and a.get("at_bar") is None:
                found += [(t, s.clip) for s in t.clip_slots if s.has_clip]
        if a.get("clip"):
            want = a["clip"].strip().lower()
            exact = [x for x in found if x[1].name.strip().lower() == want]
            found = exact or [x for x in found if want in x[1].name.lower()]
        if a.get("at_bar") is not None:
            lo = self._beats(a["at_bar"])
            if a.get("at_bars"):
                hi = lo + float(a["at_bars"]) * self.bar_beats()
                found = [x for x in found if lo - EPS <= x[1].start_time < hi - EPS]
            else:
                found = [x for x in found if x[1].start_time - EPS <= lo < x[1].end_time - EPS]
        if not found:
            raise OpError(L("Dort finde ich keinen passenden Clip"))
        if len(found) > MAX_CLIPS:
            raise OpError(L("Das wären %d Clips, höchstens %d auf einmal") % (len(found), MAX_CLIPS))
        return found

    def _owner(self, clip):
        for t in self.song.tracks:
            if any(same(clip, c) for c in getattr(t, "arrangement_clips", ()) or ()):
                return t
            if any(s.has_clip and same(clip, s.clip) for s in t.clip_slots):
                return t
        raise OpError(L("Ich finde die Spur zu diesem Clip nicht"))

    @staticmethod
    def _label(found):
        if len(found) == 1:
            return L("Clip „%s“ auf %s") % (found[0][1].name or L("ohne Namen"), found[0][0].name)
        names = []
        for t, _ in found:
            if t.name not in names:
                names.append(t.name)
        return L("%d Clips auf %s") % (len(found), ", ".join(names))

    def clip_list(self, t, limit=80):
        out = []
        for x in self._expand(t):
            for c in list(getattr(x, "arrangement_clips", ()) or ())[:limit - len(out)]:
                out.append({"track": x.name, "name": c.name, "bar": self._bar(c.start_time), "end_bar": self._bar(c.end_time), "off": bool(c.muted)})
        return out

    # ---- copying and moving -------------------------------------------------
    def _arrangement_only(self, found):
        if not all(c.is_arrangement_clip for _, c in found):
            raise OpError(L("Das geht nur mit Clips im Arrangement"))

    def _check_free(self, t, start, end, ignore, a):
        if a.get("overwrite"):
            return
        for c in t.arrangement_clips:
            if any(same(c, i) for i in ignore):
                continue
            if c.start_time < end - EPS and c.end_time > start + EPS:
                gone = start <= c.start_time + EPS and end >= c.end_time - EPS
                raise OpError(L("Auf %s liegt dort schon „%s“ (Takt %g bis %g), der Clip %s. Sag „überschreiben“, wenn das okay ist.")
                              % (t.name, c.name or L("ohne Namen"), self._bar(c.start_time), self._bar(c.end_time), L("wäre dann weg") if gone else L("würde dadurch gekürzt")))

    def _copy(self, src_len, target, clip, start):
        new = target.duplicate_clip_to_arrangement(clip, start)
        if new is None or abs(new.start_time - start) > EPS or abs((new.end_time - new.start_time) - src_len) > EPS:
            raise OpError(L("Live hat den Clip nicht wie erwartet kopiert. Bitte mit Rückgängig prüfen"))
        return new

    def _target_track(self, a, ids, found):
        """None keeps every clip on its own track."""
        if not a.get("to_track"):
            return None
        t = self._targets({"tracks": [a["to_track"]]}, ids)[0]
        if len({id(x) for x, _ in found}) > 1:
            raise OpError(L("Auf eine andere Spur geht nur von einer Spur aus"))
        if any(c.is_audio_clip == bool(t.has_midi_input) for _, c in found):
            raise OpError(L("%s hat eine andere Spurart als der Clip") % t.name)
        return t

    def op_move_clip(self, a, ids):
        found = self._find(a, ids, True)
        self._arrangement_only(found)
        first = min(c.start_time for _, c in found)
        if a.get("to_bar") is not None:
            by = self._beats(a["to_bar"]) - first
        elif a.get("by_ms") is not None:
            by = float(a["by_ms"]) / 60000.0 * self.song.tempo
        elif a.get("by_beats") is not None:
            by = float(a["by_beats"])
        elif a.get("by_bars") is not None:
            by = float(a["by_bars"]) * self.bar_beats()
        elif a.get("to_track"):
            by = 0.0
        else:
            raise OpError(L("Wohin soll der Clip?"))
        if first + by < -EPS:
            raise OpError(L("Der Clip läge vor dem Songanfang"))
        other = self._target_track(a, ids, found)
        moving = [c for _, c in found]
        plan = [(t, other or t, c, c.start_time, c.end_time, max(0.0, c.start_time + by)) for t, c in found]
        for t, to, c, s, e, dest in plan:
            self._check_free(to, dest, dest + e - s, moving, a)
        label = self._label(found)
        # Front clip first in the direction of travel, so clips never run into each other.
        for t, to, c, s, e, dest in sorted(plan, key=lambda p: p[3], reverse=by > 0):
            if to is t and abs(dest - s) < EPS:
                continue
            if to is t and dest < e - EPS and dest + e - s > s + EPS:
                # Copying onto itself would cut the original: go through free space behind the song.
                park = (int(max(self.song.last_event_time, dest + e - s) / self.bar_beats()) + 8) * self.bar_beats()
                tmp = self._copy(e - s, t, c, park)
                t.delete_clip(c)
                self._copy(e - s, t, tmp, dest)
                t.delete_clip(tmp)
            else:
                self._copy(e - s, to, c, dest)
                t.delete_clip(c)
        where = L(" auf %s") % other.name if other else ""
        if a.get("by_ms") is not None:
            return L("%s um %g ms verschoben%s") % (label, float(a["by_ms"]), where)
        return L("%s verschoben nach Takt %g%s") % (label, self._bar(first + by), where)

    def op_duplicate_clip(self, a, ids):
        found = self._find(a, ids, True)
        count = int(a.get("count") or 1)
        if not 1 <= count <= 64 or count * len(found) > MAX_CLIPS:
            raise OpError(L("So viele Kopien auf einmal mache ich nicht"))
        other = self._target_track(a, ids, found)
        if not found[0][1].is_arrangement_clip:
            t, c = found[0]
            if a.get("to_bar") is None:
                if other or count > 1:
                    raise OpError(L("Für Session-Clips bitte einen Takt im Arrangement nennen"))
                t.duplicate_clip_slot([i for i, s in enumerate(t.clip_slots) if s.has_clip and same(s.clip, c)][0])
                return L("%s dupliziert") % self._label(found)
            if not c.is_audio_clip or c.warping:
                length = c.length
            else:
                raise OpError(L("Schalt bei diesem Session-Clip zuerst Warp ein"))
            start = self._beats(a["to_bar"])
            self._check_free(other or t, start, start + length * count, [], a)
            for i in range(count):
                (other or t).duplicate_clip_to_arrangement(c, start + i * length)
            return L("%s ins Arrangement kopiert, ab Takt %g") % (self._label(found), self._bar(start))
        first = min(c.start_time for _, c in found)
        last = max(c.end_time for _, c in found)
        start = self._beats(a["to_bar"]) if a.get("to_bar") is not None else first if other else last
        jobs = [(other or t, c, c.end_time - c.start_time, start + i * (last - first) + c.start_time - first)
                for i in range(count) for t, c in found]
        for t, c, n, dest in jobs:
            self._check_free(t, dest, dest + n, [], a)
            if any(same(t, o) and dest < x.end_time - EPS and dest + n > x.start_time + EPS for o, x in found):
                raise OpError(L("Die Kopie würde das Original überschreiben"))
        for t, c, n, dest in jobs:
            self._copy(n, t, c, dest)
        return L("%s %skopiert, ab Takt %g") % (self._label(found), L("%d-mal ") % count if count > 1 else "", self._bar(start))

    def op_delete_clip(self, a, ids):
        found = self._find(a, ids, bool(a.get("tracks")))
        label = self._label(found)
        for t, c in found:
            t.delete_clip(c)
        return L("%s gelöscht") % label

    def op_create_clip(self, a, ids):
        ts = self._targets(a, ids)
        start, n = self._beats(a.get("at_bar") or 1), float(a.get("bars") or 4) * self.bar_beats()
        for t in ts:
            if not t.has_midi_input:
                raise OpError(L("Leere Clips gehen nur auf MIDI-Spuren"))
            self._check_free(t, start, start + n, [], a)
        for t in ts:
            c = t.create_midi_clip(start, n)
            if a.get("name") and c is not None:
                c.name = a["name"]
        return L("Leerer MIDI-Clip auf %s, Takt %g, %g Takte") % (self._names(ts), self._bar(start), n / self.bar_beats())

    # ---- clip settings ------------------------------------------------------
    def _on_clips(self, a, ids, fn, text):
        found = self._find(a, ids)
        for _, c in found:
            fn(c)
        return "%s: %s" % (self._label(found), text)

    def op_clip_off(self, a, ids): return self._on_clips(a, ids, lambda c: setattr(c, "muted", True), L("ausgeschaltet"))
    def op_clip_on(self, a, ids): return self._on_clips(a, ids, lambda c: setattr(c, "muted", False), L("eingeschaltet"))

    def op_clip_rename(self, a, ids):
        if not a.get("name"):
            raise OpError(L("Name fehlt"))
        return self._on_clips(a, ids, lambda c: setattr(c, "name", a["name"]), L("heißt jetzt „%s“") % a["name"])

    def op_clip_color(self, a, ids):
        color = self._color(a)
        return self._on_clips(a, ids, lambda c: setattr(c, "color", color), L("neue Farbe"))

    def op_warp(self, a, ids):
        mode, on = a.get("mode"), a.get("on")
        if mode is not None and mode not in WARP:
            raise OpError(L("Warp-Modus '%s' kenne ich nicht") % mode)
        found = [x for x in self._find(a, ids) if x[1].is_audio_clip]
        if not found:
            raise OpError(L("Warp gibt es nur bei Audio-Clips"))
        if mode is not None and any(WARP[mode] not in list(c.available_warp_modes) for _, c in found):
            raise OpError(L("Dieser Warp-Modus ist für den Clip nicht verfügbar"))
        for _, c in found:
            if on is not None or mode is not None:
                c.warping = on is not False
            if mode is not None and on is not False:
                c.warp_mode = WARP[mode]
        return "%s: Warp %s" % (self._label(found), L("aus") if on is False else mode or L("an"))

    def op_clip_loop(self, a, ids):
        on = a.get("on") is not False
        found = self._find(a, ids)
        for _, c in found:
            if on and c.is_audio_clip and not c.warping:
                raise OpError(L("Zum Loopen muss bei „%s“ Warp an sein") % c.name)
        for _, c in found:
            c.looping = on
            if on and a.get("bars"):
                c.loop_end = c.loop_start + float(a["bars"]) * self.bar_beats()
        return "%s: Loop %s" % (self._label(found), L("aus") if not on else L("an, %g Takte") % float(a["bars"]) if a.get("bars") else L("an"))

    def op_double_loop(self, a, ids):
        found = self._find(a, ids)
        if any(c.is_audio_clip for _, c in found):
            raise OpError(L("Das geht nur mit MIDI-Clips"))
        for _, c in found:
            c.duplicate_loop()
        return L("%s: Inhalt verdoppelt") % self._label(found)

    def op_groove(self, a, ids):
        grooves = list(self.song.groove_pool.grooves)
        if a.get("on") is False:
            raise OpError(L("Einen Groove kann Live nur von Hand entfernen: im Clip unter Groove „None“ wählen"))
        g = pick(grooves, a.get("name"), L("Groove im Groove-Pool"))
        return self._on_clips(a, ids, lambda c: setattr(c, "groove", g), "Groove %s" % g.name)

    def op_groove_amount(self, a, ids):
        n = float(a.get("number") if a.get("number") is not None else -1)
        if not 0 <= n <= 130:
            raise OpError(L("Groove-Stärke geht von 0 bis 130 Prozent"))
        self.song.groove_amount = n / 100.0
        return L("Groove-Stärke %g %%") % n

    # ---- playhead and markers -----------------------------------------------
    @staticmethod
    def _until(test, seconds=1.5):
        end = time.time() + seconds
        while not test():
            if time.time() > end:
                return False
            yield
        return True

    def _seek(self, beats):
        """Live applies a new song position a moment later, so wait for it."""
        s = self.song
        s.current_song_time = beats
        if not s.is_playing and not (yield from self._until(lambda: abs(s.current_song_time - beats) < EPS)):
            raise OpError(L("Live ist nicht zu Takt %g gesprungen") % self._bar(beats))

    def _start(self):
        """Play from the visible position. continue_playing() and a plain
        start_playing() both ignore a position that was set while stopped."""
        s = self.song
        s.start_time = s.current_song_time
        s.start_playing()

    def _cue(self, name):
        return pick(list(self.song.cue_points), name, "Marker")

    def _toggle_cue(self, beats):
        """Live only adds or deletes markers at the playhead: go there, act, return."""
        s = self.song
        n, back = len(s.cue_points), s.current_song_time
        if beats is not None and abs(back - beats) > EPS:
            if s.is_playing:
                raise OpError(L("Dafür muss die Wiedergabe gestoppt sein"))
            yield from self._seek(beats)
        s.set_or_delete_cue()
        ok = yield from self._until(lambda: len(s.cue_points) != n)
        if beats is not None and abs(s.current_song_time - back) > EPS:
            yield from self._seek(back)
        if not ok:
            raise OpError(L("Live hat den Marker nicht geändert"))

    def op_set_marker(self, a, ids):
        s = self.song
        beats = self._beats(a["bar"]) if a.get("bar") is not None else None
        here = s.current_song_time if beats is None else beats
        old = [c for c in s.cue_points if abs(c.time - here) < EPS]
        if old:
            if not a.get("name"):
                raise OpError(L("Dort ist schon der Marker „%s“") % old[0].name)
            old[0].name = a["name"]
            return L("Der Marker dort heißt jetzt „%s“") % a["name"]
        before = [c.time for c in s.cue_points]
        yield from self._toggle_cue(beats)
        new = [c for c in s.cue_points if not any(abs(c.time - t) < 1e-6 for t in before)]
        if len(new) != 1:
            raise OpError(L("Ich finde den neuen Marker nicht"))
        if a.get("name"):
            new[0].name = a["name"]
        return L("Marker „%s“ bei Takt %g") % (new[0].name, self._bar(new[0].time))

    def op_rename_marker(self, a, ids):
        if not a.get("to_name"):
            raise OpError(L("Neuer Name fehlt"))
        c = self._cue(a.get("name"))
        old, c.name = c.name, a["to_name"]
        return L("Marker „%s“ heißt jetzt „%s“") % (old, a["to_name"])

    def op_delete_marker(self, a, ids):
        c = self._cue(a.get("name"))
        name, n = c.name, len(self.song.cue_points)
        yield from self._toggle_cue(c.time)
        if len(self.song.cue_points) != n - 1:
            raise OpError(L("Marker „%s“ wurde nicht gelöscht") % name)
        return L("Marker „%s“ gelöscht") % name

    def op_next_marker(self, a, ids):
        if not self.song.can_jump_to_next_cue:
            raise OpError(L("Danach kommt kein Marker mehr"))
        self.song.jump_to_next_cue()
        return L("Zum nächsten Marker")

    def op_prev_marker(self, a, ids):
        if not self.song.can_jump_to_prev_cue:
            raise OpError(L("Davor ist kein Marker"))
        self.song.jump_to_prev_cue()
        return L("Zum vorigen Marker")

    def op_play(self, a, ids):
        if a.get("bar") is not None:
            yield from self._seek(self._beats(a["bar"]))
        if not self.song.is_playing:
            self._start()
        return L("Läuft") if a.get("bar") is None else L("Läuft ab Takt %g") % a["bar"]

    # ---- recording ----------------------------------------------------------
    def op_record(self, a, ids):
        s = self.song
        armed = [t.name for t in s.tracks if t.can_be_armed and t.arm]
        if not armed:
            raise OpError(L("Es ist keine Spur scharf geschaltet"))
        if a.get("bar") is not None:
            if s.is_playing:
                raise OpError(L("Dafür muss die Wiedergabe gestoppt sein"))
            yield from self._seek(self._beats(a["bar"]))
        s.record_mode = True
        if not s.is_playing:
            self._start()
        return L("Aufnahme läuft auf %s") % ", ".join(armed)

    def op_punch(self, a, ids):
        side, on = a.get("side") or "both", a.get("on") is not False
        if side not in ("in", "out", "both"):
            raise OpError(L("Punch geht mit in, out oder both"))
        out = []
        if a.get("bar") is not None:
            self._set_loop_range(a["bar"], a.get("bars") or 4)
            out.append(L("Bereich Takt %g bis Ende Takt %g") % (float(a["bar"]), float(a["bar"]) + float(a.get("bars") or 4) - 1))
        if side != "out":
            self.song.punch_in = on
            out.append("Punch-In %s" % (L("an") if on else L("aus")))
        if side != "in":
            self.song.punch_out = on
            out.append("Punch-Out %s" % (L("an") if on else L("aus")))
        return ", ".join(out)

    def op_overdub(self, a, ids):
        self.song.arrangement_overdub = a.get("on") is not False
        return "MIDI-Overdub %s" % (L("an") if self.song.arrangement_overdub else L("aus"))

    def op_capture(self, a, ids):
        if not self.song.can_capture_midi:
            raise OpError(L("Es gibt gerade nichts zum Einfangen. Die MIDI-Spur muss scharf sein oder Monitoring haben"))
        self.song.capture_midi()
        return L("Zuletzt Gespieltes eingefangen")

    def op_record_quantize(self, a, ids):
        grid = a.get("grid") or "1/16"
        if grid not in RECORD_GRIDS:
            raise OpError(L("Raster '%s' kenne ich nicht") % grid)
        self.song.midi_recording_quantization = RECORD_GRIDS[grid]
        return L("Aufnahmequantisierung %s") % (L("aus") if grid == "off" else grid)

    def op_monitor(self, a, ids):
        mode = a.get("mode")
        if mode not in MONITOR:
            raise OpError(L("Monitoring geht mit in, auto oder off"))
        ts = self._all_tracks(self._targets(a, ids))
        for t in ts:
            if not t.can_be_armed:
                raise OpError(L("%s hat kein Monitoring") % t.name)
        for t in ts:
            t.current_monitoring_state = MONITOR[mode]
        return "%s: Monitoring %s" % (self._names(ts), {"in": "In", "auto": "Auto", "off": L("aus")}[mode])

    def op_channel(self, a, ids):
        """Hardware channel such as "1" or "3/4", or a tap point on another track."""
        side = a.get("direction") or "input"
        if side not in ("input", "output"):
            raise OpError(L("Richtung muss input oder output sein"))
        want = str(a.get("name") or "").strip().lower()
        if not want:
            raise OpError(L("Kanal fehlt"))
        out = []
        for t in self._targets(a, ids):
            def options(t=t):
                return list(getattr(t, "available_%s_routing_channels" % side))

            def hit():
                return [c for c in options() if c.display_name.strip().lower() == want]
            if want[0].isdigit():  # hardware channels belong to "Ext. In" / "Ext. Out"
                ext = [x for x in getattr(t, "available_%s_routing_types" % side) if x.display_name.lower().startswith("ext")]
                if not ext:
                    raise OpError(L("%s hat keinen externen %s") % (t.name, L("Eingang") if side == "input" else L("Ausgang")))
                if getattr(t, side + "_routing_type").display_name != ext[0].display_name:
                    setattr(t, side + "_routing_type", ext[0])
                yield from self._until(lambda: bool(hit()), 1.0)
            h = hit()
            kinds = [x for x in getattr(t, "available_%s_routing_types" % side) if x.display_name.strip().lower() == want]
            if not h and kinds:  # "Resampling" or a track name is a source, not a channel
                setattr(t, side + "_routing_type", kinds[0])
                out.append("%s: %s %s" % (t.name, L("Eingang") if side == "input" else L("Ausgang"), kinds[0].display_name))
                continue
            if not h:
                raise OpError(L("%s: Kanal „%s“ gibt es nicht. Vorhanden: %s") % (t.name, a["name"], ", ".join(c.display_name for c in options()[:24]) or L("keiner")))
            setattr(t, side + "_routing_channel", h[0])
            out.append("%s: %s %s" % (t.name, L("Eingang") if side == "input" else L("Ausgang"), h[0].display_name))
        return ", ".join(out)

    def op_add_take_lane(self, a, ids):
        ts = self._targets(a, ids)
        for t in ts:
            if not t.can_be_armed or not hasattr(t, "create_take_lane"):
                raise OpError(L("%s kann keine Take-Lane bekommen") % t.name)
        for t in ts:
            t.create_take_lane()
        return L("Neue, leere Take-Lane auf %s") % self._names(ts)
