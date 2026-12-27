"""Notes, levels, sounds from the browser, scenes and key, racks and drum pads."""
import math
import os
import random
import re
import time
import unicodedata
from urllib.parse import unquote

try:
    from .util import L, OpError, clips_of, norm, number, pick, same
except ImportError:  # tests load the files directly
    from util import L, OpError, clips_of, norm, number, pick, same

EPS = 1e-4
STEP = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11, "H": 11}
NAMES = ("C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B")
CHORDS = {
    "": (0, 4, 7), "maj": (0, 4, 7), "m": (0, 3, 7), "min": (0, 3, 7), "5": (0, 7), "dim": (0, 3, 6), "aug": (0, 4, 8), "+": (0, 4, 8),
    "sus2": (0, 2, 7), "sus4": (0, 5, 7), "sus": (0, 5, 7), "6": (0, 4, 7, 9), "m6": (0, 3, 7, 9), "7": (0, 4, 7, 10), "maj7": (0, 4, 7, 11),
    "m7": (0, 3, 7, 10), "min7": (0, 3, 7, 10), "mmaj7": (0, 3, 7, 11), "dim7": (0, 3, 6, 9), "m7b5": (0, 3, 6, 10), "7sus4": (0, 5, 7, 10),
    "add9": (0, 4, 7, 14), "madd9": (0, 3, 7, 14), "9": (0, 4, 7, 10, 14), "maj9": (0, 4, 7, 11, 14), "m9": (0, 3, 7, 10, 14), "m11": (0, 3, 7, 10, 17),
    "7b9": (0, 4, 7, 10, 13), "7#9": (0, 4, 7, 10, 15), "6/9": (0, 4, 9, 14), "13": (0, 4, 10, 14, 21),
}
GRID = {"1/2": 2.0, "1/4": 1.0, "1/4T": 2 / 3.0, "1/8": .5, "1/8T": 1 / 3.0, "1/16": .25, "1/16T": 1 / 6.0, "1/32": .125}
DRUMS = (  # note, words that name the sound; more specific sounds first
    (42, ("closed hat", "closed hihat", "hihat closed", "hat closed", "closed", "hh", "chh")), (46, ("open hat", "open hihat", "hihat open", "hat open", "open", "ohh")),
    (37, ("rim", "side stick", "stick")), (39, ("clap",)), (49, ("crash", "cymbal")), (51, ("ride",)), (54, ("tambourine", "tamb")),
    (45, ("tom mid", "mid tom")), (48, ("tom hi", "high tom", "tom high")), (41, ("tom low", "low tom", "floor", "tom")), (44, ("shaker", "pedal hat")),
    (56, ("cowbell",)), (43, ("perc", "conga", "bongo", "percussion")), (36, ("kick", "bass drum", "bassdrum", "bd")), (38, ("snare", "sd")), (42, ("hat", "hihat")),
)
AUDIO = (".wav", ".aif", ".aiff", ".flac", ".mp3", ".ogg", ".m4a", ".rex", ".rx2")
KINDS = {"preset": "Preset", "kit": "Drum-Kit", "sample": "Sample"}


def pitch(name):
    """'C3' -> 60, as Live writes it."""
    m = re.match(r"\s*([A-Ha-h])([#b♯♭]?)(-?\d)\s*$", str(name))
    if not m:
        raise OpError(L("Die Note „%s“ kenne ich nicht") % name)
    p = STEP[m.group(1).upper()] + {"": 0, "#": 1, "♯": 1, "b": -1, "♭": -1}[m.group(2)] + (int(m.group(3)) + 2) * 12
    if not 0 <= p <= 127:
        raise OpError(L("Die Note „%s“ liegt außerhalb des MIDI-Bereichs") % name)
    return p


def note_name(p):
    return "%s%d" % (NAMES[p % 12], p // 12 - 2)


def root(text):
    m = re.match(r"\s*([A-Ha-h])([#b♯♭]?)", str(text))
    if not m:
        raise OpError(L("Den Grundton in „%s“ kenne ich nicht") % text)
    return (STEP[m.group(1).upper()] + {"": 0, "#": 1, "♯": 1, "b": -1, "♭": -1}[m.group(2)]) % 12, str(text)[m.end():].strip()


def chord(name):
    """'F#m7/C#' -> (root, intervals, bass)"""
    text, _, bass = str(name).strip().partition("/")
    if bass and not re.match(r"[A-Ha-h][#b♯♭]?$", bass):
        text, bass = str(name).strip(), ""
    r, kind = root(text)
    kind = kind.replace("M7", "maj7").replace("Δ", "maj7").replace("ø", "m7b5").replace("°", "dim").replace("-", "m").replace(" ", "")
    if kind not in CHORDS:
        raise OpError(L("Den Akkord „%s“ kenne ich nicht") % name)
    return r, CHORDS[kind], root(bass)[0] if bass else None


def voicings(names):
    """Chords near each other, so the hand hardly moves; a slash bass goes below."""
    out, last = [], None
    for n in names:
        r, steps, bass = chord(n)
        options = []
        base = [r + s for s in steps]
        for turn in range(len(base)):
            v = sorted(base[turn:] + [x + 12 for x in base[:turn]])
            for o in range(2, 8):
                w = [x + 12 * o for x in v]
                if 50 <= w[0] and w[-1] <= 84:
                    options.append(w)
        if last is None:
            best = min((w for w in options if w[0] % 12 == r), key=lambda w: abs(w[0] - 57))
        else:
            best = min(options, key=lambda w: sum(min(abs(x - y) for y in last) for x in w) + abs(sum(w) / float(len(w)) - sum(last) / float(len(last))))
        last = best
        out.append(([36 + bass] if bass is not None else []) + best)
    return out


def meter_db(v):
    """Live's meters are linear in dB: 0 dB is 0.9203, 6 dB more is 0.0789 more. They end at +6 dB.
    Measured in Live 12.4.17 with a limited tone from +6 to -66 dB. None means silence."""
    return None if v < .02 else min(6.0, (v - .9203) / .013155)


def ids_of(devices):
    """Comparable even after Live has deleted a device."""
    return [getattr(d, "_live_ptr", None) or id(d) for d in devices]


def say_db(x):
    return L("still") if x is None else L("+6 dB oder mehr") if x >= 5.95 else ("%+.1f dB" % (x if abs(x) >= .05 else 0)).replace(".", L(","))


class Music(object):
    # ---- notes --------------------------------------------------------------
    def _drum_rack(self, t):
        return next((d for d, _ in self._nested(t) if getattr(d, "can_have_drum_pads", False)), None)

    def _drum_note(self, t, name):
        if not name:
            raise OpError(L("Welches Pad oder welche Kette meinst du?"))
        if re.match(r"\s*[A-Ha-h][#b♯♭]?-?\d\s*$", str(name)):
            return pitch(name)
        rack = self._drum_rack(t)
        pads = [p for p in rack.drum_pads if p.chains] if rack else []
        want = norm(name)
        words = next((w for _, w in DRUMS if want in [norm(x) for x in w]), None) or next((w for _, w in DRUMS if any(norm(x) in want for x in w)), (name,))
        for test in (lambda n: n == want, lambda n: want in n, lambda n: any(norm(w) in n for w in words)):
            hit = [p for p in pads if test(norm(p.name))]
            if hit:
                return hit[0].note
        if pads:
            raise OpError(L("Im Drum Rack auf %s finde ich kein Pad für „%s“. Vorhanden: %s") % (t.name, name, ", ".join("%s (%s)" % (p.name, note_name(p.note)) for p in pads[:24])))
        found = next((n for n, w in DRUMS if w is words), None)
        if found is None:
            raise OpError(L("Welche Note „%s“ sein soll, weiß ich nicht. Nenn mir eine wie C1") % name)
        return found

    def _pattern(self, t, a):
        """(notes as (pitch, start, length, velocity), length of the whole in beats)"""
        bar = self.bar_beats()
        want = float(a["bars"]) * bar if a.get("bars") else None
        out = []
        if a.get("chords"):
            each = float(a.get("every_beats") or bar)
            v = voicings(a["chords"])
            total = want or each * len(v)
            style = a.get("mode") or "hold"
            i = 0
            while i * each < total - EPS and i < 512:
                at, ps = i * each, v[i % len(v)]
                if style == "hold":
                    hits = [(0.0, each, ps)]
                elif style == "arp":
                    g = GRID.get(a.get("grid") or "1/8", .5)
                    hits = [(k * g, g, [ps[k % len(ps)]]) for k in range(int(round(each / g)))]
                elif style in ("quarters", "eighths", "offbeat"):
                    g = .5 if style == "eighths" else 1.0
                    hits = [(k * g + (.5 if style == "offbeat" else 0), g * .5, ps) for k in range(int(round(each / g)))]
                else:
                    raise OpError(L("Die Spielweise „%s“ kenne ich nicht") % style)
                out += [(p, at + s, n, 90) for s, n, chord_ in hits for p in chord_]
                i += 1
        if a.get("drums"):
            g = GRID.get(a.get("grid") or "1/16")
            if not g:
                raise OpError(L("Raster '%s' kenne ich nicht") % a.get("grid"))
            lines = [(self._drum_note(t, d.get("sound")), re.sub(r"[\s|]", "", d.get("steps") or "")) for d in a["drums"]]
            if any(not s or re.search(r"[^xXo.\-]", s) for _, s in lines):
                raise OpError(L("Das Drum-Muster kann ich nicht lesen"))
            longest = max(len(s) for _, s in lines) * g
            total = want or max(4 * bar, math.ceil(longest / bar - EPS) * bar)
            for p, s in lines:
                for k in range(int(round(total / g))):
                    c = s[k % len(s)]
                    if c in "xXo":
                        out.append((p, k * g, g, {"x": 100, "X": 120, "o": 50}[c]))
        if a.get("notes"):
            base = []
            for n in a["notes"]:
                length = float(n.get("beats") or 1)
                if length <= 0 or float(n.get("at") or 0) < 0:
                    raise OpError(L("Notenlängen und Positionen müssen positiv sein"))
                base += [(pitch(p), float(n.get("at") or 0), length, float(n.get("velocity") or 100)) for p in re.split(r"[\s,+]+", str(n.get("pitch")).strip())]
            span = max(s + n for _, s, n, _ in base)
            rep = float(a.get("repeat_beats") or 0)
            total = want or (4 * bar if rep else math.ceil(span / bar - EPS) * bar)
            k = 0
            while k == 0 or (rep > 0 and k * rep < total - EPS and k < 512):
                out += [(p, s + k * rep, n, v) for p, s, n, v in base]
                k += 1
        if not out:
            raise OpError(L("Es sind keine Noten angegeben"))
        swing = max(0.0, min(100.0, float(a.get("swing") or 0))) / 100.0 / 12.0
        if swing:
            out = [(p, s + (swing if abs((s / .25) % 2 - 1) < .01 else 0), n, v) for p, s, n, v in out]
        out = [(p, s, min(n, total - s), v) for p, s, n, v in out if s < total - EPS]
        if len(out) > 4000:
            raise OpError(L("Das wären %d Noten, so viele schreibe ich nicht auf einmal") % len(out))
        return out, total

    @staticmethod
    def _add(clip, notes):
        try:
            from Live.Clip import MidiNoteSpecification as Spec
        except ImportError:  # tests
            Spec = dict
        seen = {}
        for p, s, n, v in notes:  # Live would cut two equal notes at the same place
            seen[(p, round(s, 4))] = Spec(pitch=int(p), start_time=float(s), duration=max(.01, float(n)), velocity=max(1.0, min(127.0, float(v))))
        clip.add_new_notes(tuple(seen.values()))
        return len(seen)

    @staticmethod
    def _content(clip, beats):
        """Place inside the clip for a place in the arrangement, and how much room follows."""
        at = clip.start_marker + beats
        if clip.looping:
            size = clip.loop_end - clip.loop_start
            if at >= clip.loop_end - EPS:
                at = clip.loop_start + (at - clip.loop_start) % size
            return at, clip.loop_end - at
        return at, clip.end_marker - at

    def _slot(self, t, scene, empty=False):
        scenes = list(self.song.scenes)
        i = self._scene_index(scene) if scene is not None else next((k for k, s in enumerate(t.clip_slots) if not s.has_clip), None) if empty else None
        if i is None or i >= len(scenes):
            raise OpError(L("Auf %s ist kein Slot mehr frei") % t.name)
        return t.clip_slots[i], i

    def op_write_notes(self, a, ids):
        jobs = []  # look at every track before anything is written
        if not a.get("tracks"):
            t, c = self._find({}, ids)[0]
            if c.is_audio_clip:
                raise OpError(L("Der ausgewählte Clip ist Audio, Noten gehen nur in MIDI-Clips"))
            if not a.get("bars") and not a.get("chords"):
                a = dict(a, bars=max(1, round((c.loop_end - c.loop_start) / self.bar_beats(), 3)))
            jobs.append((t, c, None, None, self._content(c, 0 if not c.looping else c.loop_start - c.start_marker), self._pattern(t, a)))
        for t in self._targets(a, ids) if a.get("tracks") else ():
            if not getattr(t, "has_midi_input", False) or getattr(t, "is_foldable", False):
                raise OpError(L("%s ist keine MIDI-Spur, dort gehen keine Noten") % t.name)
            made = self._pattern(t, a)
            if a.get("scene") is not None:
                s, i = self._slot(t, a["scene"])
                jobs.append((t, s.clip if s.has_clip else None, s, i, (s.clip.loop_start, s.clip.loop_end - s.clip.loop_start) if s.has_clip else None, made))
                if s.has_clip and s.clip.is_audio_clip:
                    raise OpError(L("In diesem Slot liegt ein Audio-Clip"))
                continue
            start = self._beats(a["at_bar"]) if a.get("at_bar") is not None else math.floor(self.song.current_song_time / self.bar_beats() + EPS) * self.bar_beats()
            here = next((c for c in clips_of(t) if c.start_time - EPS <= start < c.end_time - EPS), None)
            if here is None:
                self._check_free(t, start, start + made[1], [], a)
            jobs.append((t, here, None, start, self._content(here, start - here.start_time) if here else None, made))
        out = []
        for t, c, slot, where, room, (notes, total) in jobs:
            old, cut = c is not None, ""
            if not old and slot is not None:
                slot.create_clip(total)
                c = slot.clip
            elif not old:
                c = t.create_midi_clip(where, total)
            at, free = room or (0.0, total)
            if total > free + EPS:
                notes, cut = [(p, s, min(n, free - s), v) for p, s, n, v in notes if s < free - EPS], L(", am Clip-Ende abgeschnitten")
            if old and a.get("overwrite"):
                c.remove_notes_extended(0, 128, at, min(total, free))
            n = self._add(c, [(p, s + at, k, v) for p, s, k, v in notes])
            if not old and a.get("name"):
                c.name = a["name"]
            place = L("Szene %d") % (where + 1) if slot is not None else L("Takt %g") % self._bar(where if where is not None else c.start_time)
            what = " (%s)" % " – ".join(a["chords"]) if a.get("chords") else ""
            out.append(L("%s: %d Noten%s %s, %s, %g Takt(e)%s") % (t.name, n, what, (L("im vorhandenen Clip ersetzt") if a.get("overwrite") else L("in den vorhandenen Clip dazugeschrieben")) if old else L("geschrieben"),
                                                               place, round(min(total, free) / self.bar_beats(), 3), cut))
        return "\n".join(out)

    def _scale_notes(self, name=None):
        s = self.song
        if name:
            r, kind = root(name)
            kind = norm(kind) or "major"
            table = {"major": (0, 2, 4, 5, 7, 9, 11), "dur": (0, 2, 4, 5, 7, 9, 11), "minor": (0, 2, 3, 5, 7, 8, 10), "moll": (0, 2, 3, 5, 7, 8, 10), "m": (0, 2, 3, 5, 7, 8, 10),
                     "dorian": (0, 2, 3, 5, 7, 9, 10), "phrygian": (0, 1, 3, 5, 7, 8, 10), "lydian": (0, 2, 4, 6, 7, 9, 11), "mixolydian": (0, 2, 4, 5, 7, 9, 10),
                     "harmonicminor": (0, 2, 3, 5, 7, 8, 11), "minorpentatonic": (0, 3, 5, 7, 10), "majorpentatonic": (0, 2, 4, 7, 9)}
            if kind not in table:
                raise OpError(L("Die Tonleiter „%s“ kenne ich nicht") % name)
            return {(r + x) % 12 for x in table[kind]}
        if not s.scale_mode:
            raise OpError(L("Im Projekt ist keine Tonart eingeschaltet, nenn mir bitte eine"))
        return {(s.root_note + x) % 12 for x in s.scale_intervals}

    def op_edit_notes(self, a, ids):
        mode, num, by = a.get("mode"), a.get("number"), a.get("by")
        cs = [(t, c) for t, c in self._find(a, ids) if not c.is_audio_clip]
        if not cs:
            raise OpError(L("Das geht nur mit MIDI-Clips"))
        total = 0
        for t, c in cs:
            want = {self._drum_note(t, p) for p in re.split(r"[\s,+]+(?=[A-Ha-h][#b]?-?\d)|,", a["pitch"]) if p.strip()} if a.get("pitch") else None
            lo, hi = -1e9, 1e9
            if a.get("bar") is not None:
                if not c.is_arrangement_clip:
                    lo = c.loop_start + (float(a["bar"]) - 1) * self.bar_beats()
                else:
                    b = self._beats(a["bar"])
                    if not c.start_time - EPS <= b < c.end_time:
                        raise OpError(L("Takt %g liegt nicht in diesem Clip") % float(a["bar"]))
                    lo = self._content(c, b - c.start_time)[0]
                hi = lo + float(a.get("bars") or 1) * self.bar_beats()
            notes = c.get_all_notes_extended()
            hit = [n for n in notes if (want is None or n.pitch in want) and lo - .02 <= n.start_time < hi - .02]
            if not hit:
                continue
            if mode == "delete":
                c.remove_notes_by_id(tuple(n.note_id for n in hit))
                total += len(hit)
                continue
            if mode in ("velocity", "length", "probability") and num is None and by is None:
                raise OpError(L("Mir fehlt der Wert dazu"))
            if mode == "pitch" and any(not 0 <= n.pitch + int(by or 0) <= 127 for n in hit):
                raise OpError(L("Noten würden den MIDI-Bereich verlassen"))
            scale = self._scale_notes(a.get("name")) if mode == "to_scale" else None
            starts = sorted({round(n.start_time, 3) for n in hit})
            for n in hit:
                if mode == "velocity":
                    n.velocity = max(1.0, min(127.0, float(num) if num is not None else n.velocity + float(by)))
                elif mode == "length":  # percent of the present length
                    n.duration = max(.02, n.duration * (float(num) if num is not None else 100 + float(by)) / 100.0)
                elif mode == "legato":
                    later = next((s for s in starts if s > n.start_time + .02), None)
                    n.duration = (later if later is not None else max(n.start_time + n.duration, c.loop_end)) - n.start_time
                elif mode == "humanize":
                    k = float(num if num is not None else 30) / 100.0
                    n.start_time = max(0.0, n.start_time + random.uniform(-.06, .06) * k)
                    n.velocity = max(1.0, min(127.0, n.velocity + random.uniform(-30, 30) * k))
                elif mode == "probability":
                    n.probability = max(0.0, min(1.0, (float(num) if num is not None else n.probability * 100 + float(by)) / 100.0))
                elif mode == "pitch":
                    n.pitch += int(by or 0)
                elif mode == "to_scale":
                    n.pitch = min(range(max(0, n.pitch - 6), min(128, n.pitch + 7)), key=lambda p: (p % 12 not in scale, abs(p - n.pitch)))
                else:
                    raise OpError(L("Diese Notenbearbeitung kenne ich nicht"))
            c.apply_note_modifications(notes)
            total += len(hit)
        if not total:
            raise OpError(L("Dort finde ich keine passenden Noten"))
        text = {"delete": L("gelöscht"), "velocity": L("in der Lautstärke geändert"), "length": L("in der Länge geändert"), "legato": L("auf Legato gesetzt"), "humanize": L("leicht verschoben und in der Stärke variiert"),
                "probability": L("in der Wahrscheinlichkeit geändert"), "pitch": L("um %+d Halbtöne verschoben") % int(by or 0), "to_scale": L("an die Tonleiter angepasst")}[mode]
        return L("%s: %d Noten %s") % (", ".join(sorted({t.name for t, _ in cs})), total, text)

    def note_text(self, c, limit=48):
        """'C3 0 1 100; ...' = pitch, start and length in beats, velocity"""
        ns = sorted(c.get_all_notes_extended(), key=lambda n: (n.start_time, n.pitch))
        out = "; ".join("%s %g %g %d" % (note_name(n.pitch), round(n.start_time, 2), round(n.duration, 2), n.velocity) for n in ns[:limit])
        return out + ("; ... (%d notes)" % len(ns) if len(ns) > limit else "")

    # ---- levels -------------------------------------------------------------
    def op_levels(self, a, ids):
        s = self.song
        side = "input" if a.get("side") == "in" else "output"
        if a.get("tracks"):
            ts = self._targets(a, ids)
        elif side == "input":
            ts = [t for t in s.tracks if t.can_be_armed and t.arm]
            if not ts:
                raise OpError(L("Es ist keine Spur scharf. Nenn mir die Spur, deren Eingang ich prüfen soll"))
        else:
            ts = [t for t in s.tracks] + list(s.return_tracks)
        ts = [t for t in ts if (side == "input" and t.has_audio_input) or (side == "output" and t.has_audio_output)]
        if not ts:
            raise OpError(L("Diese Spuren geben kein Audio aus"))
        with_main = side == "output" and not any(same(t, s.master_track) for t in ts)
        if with_main:
            ts.append(s.master_track)
        started, back = False, s.current_song_time
        bars = max(.25, min(32.0, float(a.get("bars") or 4)))
        if side == "output" and (not s.is_playing or a.get("bar") is not None):
            if s.record_mode or s.session_record:
                raise OpError(L("Die Aufnahme ist eingeschaltet, deshalb spiele ich nichts ab. Schalt sie erst aus"))
            if a.get("bar") is not None:
                s.current_song_time = self._beats(a["bar"])
                if s.is_playing:
                    yield
                else:
                    s.start_time = self._beats(a["bar"])
            if not s.is_playing:
                s.start_time = s.current_song_time if a.get("bar") is None else self._beats(a["bar"])
                started = True
        seconds = min(60.0, bars * self.bar_beats() * 60.0 / s.tempo) if side == "output" else 6.0
        peak = [0.0] * len(ts)
        self._quiet = True
        try:
            if started:
                s.start_playing()
            yield
            begin, first = time.time(), s.current_song_time
            while time.time() - begin < seconds:
                for i, t in enumerate(ts):
                    peak[i] = max(peak[i], getattr(t, side + "_meter_left"), getattr(t, side + "_meter_right"))
                if side == "output" and not s.is_playing:
                    break
                yield
        finally:
            self._quiet = False
            if started:
                s.stop_playing()
                s.current_song_time = back
        got = sorted(((meter_db(p), t) for p, t in zip(peak, ts)), key=lambda x: -(x[0] if x[0] is not None else -999))
        if all(x is None for x, _ in got):
            return L("Kein Signal, es war überall still.") if side == "output" else L("Am Eingang von %s kommt nichts an.") % self._names(ts)
        if side == "input":
            lines = [L("%s: Eingang höchstens %s%s") % (t.name, say_db(x), L(" – übersteuert, dreh am Interface leiser") if x is not None and x >= -.2 else L(" – knapp, dreh etwas leiser") if x is not None and x > -4 else "") for x, t in got]
            return "\n".join(lines)
        where = L("ab Takt %g, %.0f Sekunden lang") % (self._bar(math.floor(first / self.bar_beats()) * self.bar_beats()), time.time() - begin)
        lines = []
        main = next((x for x, t in got if same(t, s.master_track)), None)
        if any(same(t, s.master_track) for _, t in got):
            lines.append(L("Main: Spitze %s%s") % (say_db(main), L(" – übersteuert") if main is not None and main > .05 else L(" – fast am Anschlag") if main is not None and main > -.5 else L(" – übersteuert nicht") if main is not None else ""))
        rest = [(x, t) for x, t in got if not same(t, s.master_track)]
        over = [t.name for x, t in rest if x is not None and x > .05]
        if rest:
            lines.append(L("Lauteste Spuren: ") + ", ".join("%s %s" % (t.name, say_db(x)) for x, t in rest[:6] if x is not None) if with_main and len(rest) > 1 else "\n".join(L("%s: Spitze %s") % (t.name, say_db(x)) for x, t in rest))
        if over:
            lines.append(L("Über 0 dB: %s. Das verzerrt erst am Main oder beim Export, aber dort fehlt dir Luft.") % ", ".join(over))
        return "\n".join(lines) + L("\nGemessen %s.") % where

    def op_hear(self, a, ids):
        """Plays a part while PlugShelf listens. Solo, loop and position are put back afterwards."""
        s, bar = self.song, self.bar_beats()
        if s.record_mode or s.session_record:
            raise OpError(L("Die Aufnahme ist eingeschaltet, deshalb spiele ich nichts ab. Schalt sie erst aus"))
        ts = [t for t in self._targets(a, ids) if not same(t, s.master_track)] if a.get("tracks") else []
        end, per = self._last_clip_end(), 60.0 / s.tempo
        running = s.is_playing and a.get("bar") is None and a.get("mode") != "whole"
        if a.get("mode") == "whole":
            if not end:
                raise OpError(L("Im Arrangement liegt noch nichts, das ich hören könnte"))
            start, beats = 0.0, end
        else:
            start = self._beats(a["bar"]) if a.get("bar") is not None else s.current_song_time if running else math.floor(s.current_song_time / bar + EPS) * bar
            beats = max(float(a.get("bars") or 16) * bar, 14.0 / per)  # less is too little to measure
            if not running:
                if start >= end - EPS and a.get("bar") is None:
                    start = 0.0
                if start >= end - EPS:
                    raise OpError(L("Ab Takt %g liegt im Arrangement nichts") % self._bar(start))
                beats = min(beats, end - start)
        seconds = beats * per
        if seconds > 900:
            raise OpError(L("Das wären %d Minuten, höchstens 15 höre ich am Stück") % (seconds / 60))
        everyone = list(s.tracks) + list(s.return_tracks)
        solos, loop, back = [(t, t.solo) for t in everyone], s.loop, s.current_song_time
        self._quiet = True
        try:
            if ts:
                for t in everyone:
                    t.solo = any(same(t, x) for x in ts)
            if not running:
                if s.is_playing:
                    s.stop_playing()
                    yield
                s.loop = False
                s.current_song_time = start
                s.start_time = start
                yield
                s.start_playing()
            yield
            begin = time.time()
            while time.time() - begin < seconds:
                if not s.is_playing:  # the user pressed stop: take what there is
                    break
                yield
            took = time.time() - begin
        finally:
            self._quiet = False
            if not running:
                s.stop_playing()
                s.loop = loop
                s.current_song_time = back
            for t, on in solos if ts else ():
                try:
                    t.solo = on
                except Exception:  # deleted meanwhile
                    pass
        return L("%s ab Takt %g, %d Sekunden") % (self._names(ts) if ts else L("Der ganze Mix"), self._bar(math.floor(start / bar + EPS) * bar), round(took))

    # ---- sounds from the browser --------------------------------------------
    def _crawl_library(self):
        b = self._app.browser
        roots = [("drums", "kit"), ("sounds", "preset"), ("instruments", "preset"), ("audio_effects", "preset"), ("midi_effects", "preset"), ("user_library", ""), ("samples", "sample"), ("packs", "")]
        stack = []
        for name, kind in roots:
            r = getattr(b, name, None)
            if r is not None:
                stack.append((r, kind, ""))
        stack += [(f, "", f.name) for f in getattr(b, "user_folders", ()) or ()]
        stack.reverse()
        seen = set()
        while stack:
            item, kind, path = stack.pop()
            self._reading = path + "/" + item.name
            for child in item.children:
                name = child.name
                if child.is_loadable:
                    low = name.lower()
                    k = "sample" if low.endswith(AUDIO) else (kind if kind != "sample" else "") or ("preset" if low.endswith((".adg", ".adv", ".amxd", ".vstpreset", ".aupreset")) else "")
                    if k == "kit" and not low.endswith(".adg"):
                        k = "preset"
                    if k and (low, k, path) not in seen:
                        seen.add((low, k, path))
                        self._library.append((name, k, path, child))
                if child.is_folder or (child.is_loadable and not child.name.lower().endswith(AUDIO + (".adg", ".adv", ".amxd"))):
                    stack.append((child, kind, (path + "/" + name).strip("/")))
                yield

    def _search(self, words, kind=None):
        """Best first: words in the name count more than words in the folder."""
        want = [w for w in re.split(r"[^a-z0-9äöüß#]+", str(words or "").lower()) if w]
        if not want:
            raise OpError(L("Wonach soll ich suchen?"))
        found = []
        for name, k, path, item in self._library:
            if kind and k != kind:
                continue
            n, p = name.lower(), path.lower()
            parts = re.split(r"[^a-z0-9äöüß#]+", n)
            score = [3 if w in parts else 2 if w in n else 1 if w in p else 0 for w in want]
            hit = sum(1 for x in score if x)
            if hit and hit >= len(want) - (1 if len(want) > 1 else 0) and max(score) > 0:
                found.append((-hit, -sum(score), len(n), n, name, k, path, item))
        found.sort(key=lambda x: x[:4])
        out, names = [], set()
        for x in found:
            if x[3] not in names:
                names.add(x[3])
                out.append(x[4:])
        full = [x for x in out if all(w in (x[0] + " " + x[2]).lower() for w in want)]
        if not out:
            more = "" if self._lib_crawl is None else L(" Die Bibliothek wird noch gelesen (bisher %d Sounds), versuch es gleich noch einmal.") % len(self._library)
            raise OpError(L("Zu „%s“ finde ich nichts in deinem Browser.%s") % (words, more))
        return full or out

    @staticmethod
    def _title(name):
        return re.sub(r"\.(adg|adv|amxd|wav|aiff?|flac|mp3|ogg|m4a|vstpreset|aupreset)$", "", name, flags=re.I)

    def op_browse(self, a, ids):
        hits = self._search(a.get("name"), a.get("kind_of_sound"))
        self._hits, self._at = hits, -1
        lines = ["%d. %s (%s)" % (i + 1, self._title(n), L(KINDS[k])) for i, (n, k, _, _) in enumerate(hits[:8])]
        return L("Gefunden: %d%s\n%s") % (len(hits), L(", die besten:") if len(hits) > 8 else "", "\n".join(lines))

    def op_preview(self, a, ids):
        b = self._app.browser
        if a.get("on") is False:
            b.stop_preview()
            return L("Vorhören gestoppt")
        name, _, _, item = self._choose(a)
        b.preview_item(item)
        return L("Spiele %s vor") % self._title(name)

    def _choose(self, a):
        hits, step = getattr(self, "_hits", None), a.get("mode")
        if a.get("number") is not None or step in ("next", "prev"):
            if not hits:
                raise OpError(L("Dafür muss ich erst etwas gesucht haben"))
            i = int(a["number"]) - 1 if a.get("number") is not None else self._at + (1 if step == "next" else -1)
            if not 0 <= i < len(hits):
                raise OpError(L("Mehr Treffer gibt es nicht") if i else L("Das war schon der erste Treffer"))
        else:
            self._hits, i = self._search(a.get("name"), a.get("kind_of_sound")), 0
        self._at = i
        return self._hits[i]

    def _wait(self, test, seconds=8.0):
        end = time.time() + seconds
        while not test() and time.time() < end:
            yield
        return test()

    def _path(self, item):
        """File behind a browser entry. Live names it only for its own user library; otherwise a Simpler on a short-lived track tells."""
        m = re.match(r"query:UserLibrary#(.+)", str(getattr(item, "uri", "")))
        if m:
            path = os.path.join(os.path.expanduser("~/Music/Ableton/User Library"), *[unquote(x) for x in m.group(1).split(":")])
            if os.path.isfile(path):
                return path
        s = self.song
        chosen = s.view.selected_track
        s.create_midi_track(-1)
        tmp = s.tracks[-1]
        try:
            s.view.selected_track = tmp
            yield
            self._app.browser.load_item(item)
            find = lambda: next((d.sample.file_path for d in tmp.devices if getattr(d, "sample", None)), None)
            path = yield from self._wait(find)
        finally:
            k = next((k for k, x in enumerate(s.tracks) if same(x, tmp)), None)
            if k is not None:
                s.delete_track(k)
            s.view.selected_track = chosen
        if not path:
            raise OpError(L("Diese Sample-Datei gibt Live nicht heraus"))
        return path

    def op_load_sound(self, a, ids):
        ts = self._targets(a, ids)
        if len(ts) != 1:
            raise OpError(L("Sounds lade ich immer auf eine Spur"))
        t, s, b = ts[0], self.song, self._app.browser
        before_at = getattr(self, "_at", -1)
        name, kind, _, item = self._choose(a)
        title = self._title(name)
        s.view.selected_track = t
        if a.get("pad"):
            rack = self._drum_rack(t)
            if rack is None:
                raise OpError(L("Auf %s ist kein Drum Rack") % t.name)
            note = self._drum_note(t, a["pad"])
            pad = next(p for p in rack.drum_pads if p.note == note)
            s.view.select_device(rack)
            rack.view.selected_drum_pad = pad
            yield
            now = lambda: ids_of(d for c in pad.chains for d in c.devices)
            old = now()
            b.load_item(item)
            ok = yield from self._wait(lambda: now() and now() != old, 1.5 if old else 8)
            if not ok and old:  # a pad holding a rack is not replaced, so empty it first
                pad.delete_all_chains()
                rack.view.selected_drum_pad = pad
                yield
                b.load_item(item)
                ok = yield from self._wait(now)
            if not ok:
                raise OpError(L("Live hat %s nicht auf das Pad geladen") % title)
            return L("%s: %s auf Pad %s geladen") % (t.name, title, note_name(note))
        if kind == "sample" and not t.has_midi_input:
            if not t.has_audio_input or t.is_foldable:
                raise OpError(L("Auf %s kann kein Sample liegen") % t.name)
            slot, i = self._slot(t, a.get("scene"), empty=True)
            if slot.has_clip:
                raise OpError(L("In Szene %d liegt auf %s schon ein Clip") % (i + 1, t.name))
            start = self._beats(a["at_bar"]) if a.get("at_bar") is not None else math.floor(s.current_song_time / self.bar_beats() + EPS) * self.bar_beats()
            if a.get("scene") is None:
                self._check_free(t, start, start + EPS * 2, [], a)
            path = yield from self._path(item)
            if a.get("scene") is not None:
                slot.create_audio_clip(path)
                return L("%s: %s in Szene %d geladen") % (t.name, title, i + 1)
            if not a.get("overwrite") and any(c.start_time > start + EPS for c in clips_of(t)):
                far = self.bar_beats() * (-(-self._last_clip_end() // self.bar_beats()) + 1)  # try the length where nothing is in the way
                probe = t.create_audio_clip(path, far)
                size = probe.end_time - probe.start_time
                t.delete_clip(probe)
                self._check_free(t, start, start + size, [], a)
            new = t.create_audio_clip(path, start)
            return L("%s: %s ab Takt %g eingefügt (%g Takt(e))") % (t.name, title, self._bar(start), round((new.end_time - new.start_time) / self.bar_beats(), 2))
        if not t.has_midi_input and (kind == "kit" or re.match(r"query:(Sounds|Synths|Drums|MidiFx)", str(getattr(item, "uri", "")))):
            self._at = before_at
            raise OpError(L("%s braucht eine MIDI-Spur, %s ist keine") % (title, t.name))
        old, names, count = ids_of(t.devices), [d.name for d in t.devices], len(s.tracks)
        b.load_item(item)
        ok = yield from self._wait(lambda: ids_of(t.devices) != old or len(s.tracks) != count)
        if len(s.tracks) != count:
            raise OpError(L("%s passt nicht auf %s, Live hat dafür eine neue Spur angelegt. Mit Rückgängig ist sie wieder weg") % (title, t.name))
        if not ok:
            raise OpError(L("Live hat %s nicht auf %s geladen") % (title, t.name))
        gone = [n for n, k in zip(names, old) if k not in ids_of(t.devices)]
        more = len(self._hits) - self._at - 1
        return L("%s: %s geladen%s%s") % (t.name, title, L(" (ersetzt %s)") % gone[0] if gone else "", L(". Noch %d weitere Treffer, sag „nächstes“") % more if more > 0 else "")

    def op_load_rack(self, a, ids):
        """A rack file below the User Library, written a moment ago by PlugShelf, goes on one track."""
        ts = self._targets(a, ids)
        if len(ts) != 1:
            raise OpError(L("Eine Chain lade ich immer auf eine Spur"))
        t, s, b, title = ts[0], self.song, self._app.browser, a.get("name") or ""
        parts = [unicodedata.normalize("NFC", x).lower() for x in str(a.get("path") or "").split("/") if x]
        if not parts:
            raise OpError(L("Der Name der Chain fehlt"))
        old_one = next((d.name for d in t.devices if getattr(d, "type", 0) == 1), None)
        if a.get("instrument") or a.get("core"):
            if not t.has_midi_input:
                raise OpError(L("„%s“ bringt ein eigenes Instrument mit und braucht eine MIDI-Spur, %s ist keine") % (title, t.name))
            if old_one and not a.get("overwrite"):
                raise OpError(L("„%s“ bringt ein eigenes Instrument mit, auf %s liegt aber schon %s. Nenn mir eine leere MIDI-Spur oder sag, dass ich es ersetzen soll") % (title, t.name, old_one))
        elif t.has_midi_input and not old_one:
            raise OpError(L("„%s“ besteht nur aus Effekten, und auf %s liegt noch kein Instrument") % (title, t.name))

        def find():
            item = b.user_library
            for i, part in enumerate(parts):
                names = (part, part.rsplit(".", 1)[0]) if i == len(parts) - 1 else (part,)
                item = next((c for c in item.children if unicodedata.normalize("NFC", c.name).lower() in names), None)
                if item is None:
                    return None
            return item if item.is_loadable else None
        item = yield from self._wait(find, 20.0)  # Live needs a moment to notice a new file
        if not item:
            raise OpError(L("Live zeigt „%s“ noch nicht im Browser. Versuch es gleich noch einmal") % title)
        kit = None
        if a.get("core"):
            kit = next((i for n, k, _, i in self._library if self._title(n).lower() == a["core"].lower() and k in ("kit", "preset")), None)
            if kit is None:
                raise OpError(L("Das Drum Rack „%s“ für diese Chain finde ich in deinem Browser nicht") % a["core"])
        for x in (kit, item):
            if x is None:
                continue
            s.view.selected_track = t
            yield
            old, count = ids_of(t.devices), len(s.tracks)
            b.load_item(x)
            ok = yield from self._wait(lambda: ids_of(t.devices) != old or len(s.tracks) != count, 40.0)
            if len(s.tracks) != count:
                raise OpError(L("%s passt nicht auf %s, Live hat dafür eine neue Spur angelegt. Mit Rückgängig ist sie wieder weg") % (title, t.name))
            if not ok:
                raise OpError(L("Live hat %s nicht auf %s geladen") % (title, t.name))
        out = [str(x) for x in a.get("skipped") or []]
        return L("%s: Chain „%s“ geladen%s%s") % (t.name, title, " (%s)" % a["plugins"] if a.get("plugins") else "", L(". Nicht dabei: %s") % ", ".join(out) if out else "")

    # ---- scenes, session clips, key and time signature ----------------------
    def _scene_index(self, name):
        scenes = list(self.song.scenes)
        if isinstance(name, (int, float)) or re.match(r"\s*\d+(\.0)?\s*$", str(name)):
            i = int(float(name)) - 1
            if not 0 <= i < len(scenes):
                raise OpError(L("Szene %d gibt es nicht, es sind %d") % (i + 1, len(scenes)))
            return i
        x = pick([(i, s.name) for i, s in enumerate(scenes) if s.name], name, L("Szene"), key=lambda x: x[1])
        return x[0]

    def _scene_text(self, i):
        n = self.song.scenes[i].name
        return L("Szene %d%s") % (i + 1, " (%s)" % n if n and norm(n) != str(i + 1) else "")

    def scene_list(self, limit=60):
        return [{"n": i + 1, "name": s.name} for i, s in enumerate(list(self.song.scenes)[:limit])]

    def slot_list(self, t):
        return [{"scene": i + 1, "name": s.clip.name, "playing": bool(s.clip.is_playing)} for i, s in enumerate(getattr(t, "clip_slots", ()) or ()) if s.has_clip][:40]

    def op_fire_scene(self, a, ids):
        i = self._scene_index(a.get("name") if a.get("scene") is None else a["scene"])
        scene = self.song.scenes[i]
        if any(t.can_be_armed and t.arm and not t.clip_slots[i].has_clip for t in self.song.tracks) and not a.get("overwrite"):
            raise OpError(L("Auf einer scharfen Spur ist der Slot in dieser Szene leer, dort würde die Aufnahme starten. Schalt die Spur erst unscharf"))
        scene.fire()
        return L("%s gestartet") % self._scene_text(i)

    def op_create_scene(self, a, ids):
        i = self._scene_index(a["scene"]) + 1 if a.get("scene") is not None else -1
        s = self.song.create_scene(i)
        if a.get("name"):
            s.name = a["name"]
        return L("%s angelegt") % self._scene_text(next(k for k, x in enumerate(self.song.scenes) if same(x, s)))

    def op_duplicate_scene(self, a, ids):
        i = self._scene_index(a.get("scene"))
        self.song.duplicate_scene(i)
        if a.get("name"):
            self.song.scenes[i + 1].name = a["name"]
        return L("%s verdoppelt, die Kopie ist Szene %d") % (self._scene_text(i), i + 2)

    def op_delete_scene(self, a, ids):
        i = self._scene_index(a.get("name") if a.get("scene") is None else a["scene"])
        if len(self.song.scenes) < 2:
            raise OpError(L("Die letzte Szene lässt sich nicht löschen"))
        text = self._scene_text(i)
        self.song.delete_scene(i)
        return L("%s gelöscht") % text

    def op_edit_scene(self, a, ids):
        i = self._scene_index(a.get("scene"))
        s, out = self.song.scenes[i], []
        if a.get("name"):
            s.name = a["name"]
            out.append(L("heißt jetzt %s") % s.name)
        if a.get("color"):
            s.color = self._color(a)
            out.append(L("umgefärbt"))
        if a.get("number") is not None:
            if not 20 <= float(a["number"]) <= 999:
                raise OpError(L("Das Tempo muss zwischen 20 und 999 liegen"))
            s.tempo, s.tempo_enabled = float(a["number"]), True
            out.append("Tempo %g BPM" % s.tempo)
        if a.get("value"):
            n, d = self._meter_of(a["value"])
            s.time_signature_numerator, s.time_signature_denominator, s.time_signature_enabled = n, d, True
            out.append(L("Taktart %d/%d") % (n, d))
        if not out:
            raise OpError(L("Was soll ich an der Szene ändern?"))
        return L("Szene %d: %s") % (i + 1, ", ".join(out))

    def op_fire_clip(self, a, ids):
        out = []
        for t in self._targets(a, ids):
            have = [(i, s) for i, s in enumerate(t.clip_slots) if s.has_clip]
            if a.get("scene") is not None:
                have = [x for x in have if x[0] == self._scene_index(a["scene"])]
            elif a.get("clip"):
                have = [pick(have, a["clip"], L("Session-Clip"), key=lambda x: x[1].clip.name)]
            if len(have) != 1:
                raise OpError(L("Welchen Session-Clip auf %s meinst du?") % t.name if have else L("Auf %s liegt dort kein Session-Clip") % t.name)
            out.append((t, have[0]))
        for _, (_, s) in out:
            s.fire()
        return ", ".join(L("%s: %s gestartet") % (t.name, s.clip.name or L("Clip in Szene %d") % (i + 1)) for t, (i, s) in out)

    def op_stop_clips(self, a, ids):
        if not a.get("tracks"):
            self.song.stop_all_clips()
            return L("Alle Session-Clips gestoppt")
        ts = self._targets(a, ids)
        for t in ts:
            t.stop_all_clips()
        return L("Session-Clips auf %s gestoppt") % self._names(ts)

    def op_back_to_arrangement(self, a, ids):
        self.song.back_to_arranger = False
        return L("Alle Spuren spielen wieder das Arrangement")

    def op_record_clip(self, a, ids):
        todo = []
        for t in self._targets(a, ids):
            if not t.can_be_armed:
                raise OpError(L("%s lässt sich nicht scharf schalten") % t.name)
            slot, i = self._slot(t, a.get("scene"), empty=True)
            if slot.has_clip:
                raise OpError(L("In Szene %d liegt auf %s schon ein Clip") % (i + 1, t.name))
            todo.append((t, slot, i))
        for t, slot, i in todo:
            t.arm = True
            if a.get("bars"):
                slot.fire(record_length=float(a["bars"]) * self.bar_beats())
            else:
                slot.fire()
        return ", ".join(L("%s: Aufnahme in Szene %d%s") % (t.name, i + 1, L(", %g Takt(e)") % float(a["bars"]) if a.get("bars") else "") for t, _, i in todo)

    def op_to_arrangement(self, a, ids):
        i = self._scene_index(a.get("scene"))
        start = self._beats(a["at_bar"]) if a.get("at_bar") is not None else self.bar_beats() * -(-(self._last_clip_end() - EPS) // self.bar_beats())
        ts = self._targets(a, ids) if a.get("tracks") else list(self.song.tracks)
        todo = [(t, t.clip_slots[i].clip) for t in ts if not t.is_foldable and i < len(t.clip_slots) and t.clip_slots[i].has_clip]
        if not todo:
            raise OpError(L("In %s liegen dort keine Clips") % self._scene_text(i))
        for t, c in todo:
            self._check_free(t, start, start + c.length, [], a)
        for t, c in todo:
            t.duplicate_clip_to_arrangement(c, start)
        return L("%s ab Takt %g ins Arrangement kopiert: %s") % (self._scene_text(i), self._bar(start), self._names([t for t, _ in todo]))

    @staticmethod
    def _meter_of(text):
        m = re.match(r"\s*(\d+)\s*/\s*(\d+)\s*$", str(text))
        if not m or not 1 <= int(m.group(1)) <= 99 or int(m.group(2)) not in (1, 2, 4, 8, 16):
            raise OpError(L("Die Taktart „%s“ gibt es in Live nicht") % text)
        return int(m.group(1)), int(m.group(2))

    def op_signature(self, a, ids):
        n, d = self._meter_of(a.get("value"))
        self.song.signature_numerator, self.song.signature_denominator = n, d
        return L("Taktart %d/%d") % (self.song.signature_numerator, self.song.signature_denominator)

    def op_scale(self, a, ids):
        s = self.song
        if a.get("on") is False:
            s.scale_mode = False
            return L("Tonart ausgeschaltet")
        if a.get("name"):
            r, kind = root(a["name"])
            kind = {"": "Major", "dur": "Major", "moll": "Minor", "m": "Minor"}.get(kind.lower(), " ".join(w.capitalize() for w in kind.split()))
            old = s.scale_name
            s.scale_name = kind
            if s.scale_name != kind:
                s.scale_name = old
                raise OpError(L("Die Tonleiter „%s“ kennt Live nicht") % kind)
            s.root_note = r
        s.scale_mode = True
        return L("Tonart %s %s") % (NAMES[s.root_note], s.scale_name)

    # ---- racks and drum pads ------------------------------------------------
    def _nested(self, t):
        """Every device on the track with its chain, outer ones first."""
        level, out = [(d, None) for d in t.devices], []
        while level:
            out += level
            level = [(x, c) for d, _ in level if getattr(d, "can_have_chains", False) for c in d.chains for x in c.devices]
        return out

    def _device(self, t, name, chain=None):
        if chain:
            return pick(list(self._chain(t, chain)[0].devices), name, L("Gerät"))
        try:
            return pick(list(t.devices), name, L("Gerät"))
        except OpError:
            inner = [d for d, c in self._nested(t) if c is not None]
            want = norm(name)
            if not any(want in norm(d.name) for d in inner):
                raise
            return pick(inner, name, L("Gerät"))

    def _chain(self, t, name, device=None):
        """(chain, pad or None)"""
        drum = self._drum_rack(t)
        if drum is not None and (device is None or norm(device) == norm(drum.name)):
            note = self._drum_note(t, name)
            pad = next(p for p in drum.drum_pads if p.note == note)
            if not pad.chains:
                raise OpError(L("Pad %s ist leer") % note_name(note))
            return pad.chains[0], pad
        rack = self._rack(t, device)
        return pick(list(rack.chains), name, L("Kette")), None

    def _rack(self, t, device=None):
        racks = [d for d, _ in self._nested(t) if getattr(d, "can_have_chains", False)]
        if device:
            return pick(racks, device, "Rack")
        if not racks:
            raise OpError(L("Auf %s ist kein Rack") % t.name)
        return racks[0]

    def rack_text(self, t):
        out = []
        for d, _ in self._nested(t)[:40]:
            if not getattr(d, "can_have_chains", False):
                continue
            r = {"rack": d.name, "variations": getattr(d, "variation_count", 0)}
            if getattr(d, "can_have_drum_pads", False):
                r["pads"] = {note_name(p.note): p.name for p in d.drum_pads if p.chains}
            else:
                r["chains"] = {c.name: [x.name for x in c.devices] for c in d.chains}
            out.append(r)
        return out

    def op_split_pads(self, a, ids):
        """One audio track for each sound of a Drum Rack (or chain of a rack), fed by that chain. The rack stays and keeps its notes."""
        ts = self._targets(a, ids)
        if len(ts) != 1:
            raise OpError(L("Bitte genau eine Spur mit Drum Rack nennen"))
        t = ts[0]
        rack = self._drum_rack(t) or self._rack(t, a.get("device"))
        if getattr(rack, "can_have_drum_pads", False):
            chains = []
            for p in rack.drum_pads:  # layers of a pad are chains of their own, and one chain can sit on several pads
                chains += [c for c in p.chains if c not in chains]
        else:
            chains = list(rack.chains)
        every = list(chains)
        if a.get("chain"):
            chains = []
            for x in str(a["chain"]).split(","):
                c, pad = self._chain(t, x.strip(), rack.name)
                chains += [y for y in (pad.chains if pad else [c]) if y not in chains]
        if not chains:
            raise OpError(L("In %s sind keine Sounds") % rack.name)
        if len(chains) > 32:
            raise OpError(L("%d Sounds sind zu viele für eigene Spuren, höchstens 32") % len(chains))
        song, at, made = self.song, self._index(t) + 1, []
        old, names = [c.name for c in chains], []
        for n in old:  # "Snare Drum", "Snare Drum 2"
            k = 1 + sum(1 for x in old[:len(names)] if norm(x) == norm(n))
            names.append(n if k == 1 else "%s %d" % (n, k))
        try:
            # Live tells its inputs apart by name only, and sounds of a kit often share one: every sound has a name of its own meanwhile
            for k, c in enumerate(chains):
                c.name = "GP%02d" % (k + 1)
            for k, c in enumerate(chains):
                n = song.create_audio_track(at + len(made)) or song.tracks[at + len(made)]
                made.append(n)
                n.name, n.color = names[k], t.color

                def tap(offered, end="| GP%02d | Post Mixer" % (k + 1)):
                    return [x for x in offered if x.display_name.endswith(end)]
                yield from self._listen_to(n, t, tap, L("Live gibt die einzelnen Sounds von %s nicht als Eingang frei") % rack.name)
                n.current_monitoring_state, n.arm = 0, True
            quiet = [x for x in t.available_output_routing_types if x.display_name.lower() == "sends only"]
            if not quiet:
                raise OpError(L("%s lässt sich nicht auf „Sends Only“ stellen") % t.name)
            t.output_routing_type = quiet[0]  # otherwise everything is heard twice
        except Exception:
            for n in reversed(made):
                song.delete_track(self._index(n))
            raise
        finally:
            for c, n in zip(chains, old):
                c.name = n
        for n in made:
            ids["N%d" % sum(1 for k in ids if k.startswith("N"))] = n
        text = L("%d Audiospuren für %s angelegt: %s. %s selbst geht auf „Sends Only“, damit nichts doppelt klingt. Die neuen Spuren sind scharf") % (len(made), t.name, self._names(made), t.name)
        left = [c.name for c in every if c not in chains]
        song.view.selected_track = made[0]
        self._wish_group([t] + made, a.get("name") or t.name, a)
        return text + (L(". Ohne eigene Spur und deshalb jetzt stumm: %s") % ", ".join(left) if left else "")

    def _listen_to(self, n, source, pick_, sorry, wait=3.0):
        """Track n hears the one channel of the source track that pick_ finds. Live fills both lists a moment after the track is there."""
        def sources():
            return [x for x in n.available_input_routing_types if x.display_name == source.name or x.display_name.split("-", 1)[-1] == source.name]
        yield from self._until(lambda: len(sources()) == 1, 3.0)
        found = sources()
        if len(found) != 1:
            raise OpError(L("Live bietet %s nicht eindeutig als Eingang an") % source.name)
        n.input_routing_type = found[0]
        yield from self._until(lambda: len(pick_(n.available_input_routing_channels)) == 1, wait)
        found = pick_(n.available_input_routing_channels)
        if len(found) != 1:
            raise OpError(sorry)
        want = found[0].display_name
        n.input_routing_channel = found[0]
        yield from self._until(lambda: n.input_routing_channel.display_name == want, 1.0)
        if n.input_routing_channel.display_name != want:
            raise OpError(L("Live hat den Eingang von %s nicht übernommen") % n.name)

    def _wish_group(self, ts, name, a):
        """Live's interface for control surfaces cannot group. The app does it with Live's own menu command once the actions are done."""
        if a.get("on") is not False and not any(t.group_track is not None for t in ts[:1]):
            self._group = (list(ts), name)

    def op_view(self, a, ids):
        """How Live shows the set. What a control surface may not do goes to the app, which does it in Live's window."""
        what, on, value, view = str(a.get("name") or ""), a.get("on") is not False, str(a.get("value") or ""), self._app.view
        ts = self._targets(a, ids) if a.get("tracks") else []

        def later(kind, rows=(), text=""):
            self._window.append({"what": kind, "on": on, "value": value, "rows": list(rows)})
            return text

        def show(name):
            view.show_view(name)
            view.focus_view(name)
        panes = {"browser": ("Browser", L("Browser")), "clip": ("Detail/Clip", L("Clip-Ansicht")), "devices": ("Detail/DeviceChain", L("Geräte-Ansicht")), "detail": ("Detail", L("Detailansicht"))}
        if what in ("session", "arrangement"):
            show("Session" if what == "session" else "Arranger")
            return L("Session-Ansicht") if what == "session" else L("Arrangement-Ansicht")
        if what in panes:
            name, label = panes[what]
            (view.show_view if on else view.hide_view)(name if on or what == "browser" else "Detail")
            return (L("%s eingeblendet") if on else L("%s ausgeblendet")) % label
        if what == "large":
            for name in ("Browser", "Detail"):
                (view.hide_view if on else view.show_view)(name)
            if on:
                later("side")
            return L("Browser, Detailansicht und Hilfe ausgeblendet, das Set hat den ganzen Platz") if on else L("Browser und Detailansicht wieder eingeblendet")
        if what == "groups":
            groups = [t for t in ts or list(self.song.tracks) if t.is_foldable]
            if not groups:
                raise OpError(L("Hier gibt es keine Gruppe"))
            for t in groups:
                t.fold_state = int(on)
            return (L("Eingeklappt: %s") if on else L("Ausgeklappt: %s")) % self._names(groups)
        if what == "collapse":  # one line per track in the arrangement
            for t in ts or list(self.song.tracks) + list(self.song.return_tracks) + [self.song.master_track]:
                if not t.is_foldable:  # a collapsed group would hide its tracks
                    t.view.is_collapsed = on
            return L("Spuren im Arrangement eingeklappt") if on else L("Spuren im Arrangement ausgeklappt")
        if what == "fit":
            show("Arranger")
            if value not in ("tracks", "song"):
                later("fit_song")
            if value != "song":
                if not on:
                    self.op_view({"name": "collapse", "on": False}, ids)
                later("fit_tracks")
            if not on:
                return L("Arrangement wieder in der vorigen Größe")
            return {"tracks": L("Alle Spuren ins Arrangement-Fenster eingepasst"), "song": L("Der ganze Song passt in die Breite")}.get(value, L("Das ganze Arrangement ist eingepasst: alle Spuren und die volle Länge"))
        if what == "zoom":
            if value not in ("in", "out"):
                raise OpError(L("Hinein oder heraus zoomen?"))
            show("Arranger")
            for _ in range(4):
                view.zoom_view(view.NavDirection.right if value == "in" else view.NavDirection.left, "Arranger", False)
            return L("Hineingezoomt") if value == "in" else L("Herausgezoomt")
        if what == "track_height":
            if value not in ("larger", "smaller"):
                raise OpError(L("Sollen die Spuren höher oder niedriger werden?"))
            show("Arranger")
            old = self.song.view.selected_track
            for t in ts or [old]:
                if ts:
                    self.song.view.selected_track = t
                for _ in range(2):
                    view.zoom_view(view.NavDirection.down if value == "larger" else view.NavDirection.up, "Arranger", not ts)
            self.song.view.selected_track = old
            return L("Spuren höher") if value == "larger" else L("Spuren niedriger")
        if what == "track_width":
            show("Session")
            ts = [t for t in ts or list(self.song.visible_tracks) if t in list(self.song.visible_tracks)]
            if not ts:
                raise OpError(L("Die Breite lässt sich nur bei sichtbaren normalen Spuren ändern"))
            if value not in ("narrow", "normal", "wide", "fit") and number(value) is None:
                value = "narrow"
            return later("width", ts, {"narrow": L("Spuren schmal"), "wide": L("Spuren breit"), "normal": L("Spuren in normaler Breite"), "fit": L("Spuren so schmal, dass möglichst alle zu sehen sind")}.get(value, L("Spurbreite %s") % value))
        parts = {"inputs": L("Ein- und Ausgänge"), "sends": L("Sends"), "returns": L("Return-Spuren"), "mixer": L("Mixer"), "overview": L("Übersicht")}
        if what in parts:
            return later(what, (), (L("%s eingeblendet") if on else L("%s ausgeblendet")) % parts[what])
        if what == "fullscreen":
            return later(what, (), L("Vollbild umgeschaltet"))
        if what == "size":
            return later(what, (), L("Lives Oberfläche größer") if value == "larger" else L("Lives Oberfläche auf 100 %") if value == "normal" else L("Lives Oberfläche kleiner"))
        raise OpError(L("Diese Ansicht kenne ich nicht: %s") % what)

    def op_group_tracks(self, a, ids):
        ts = []
        for t in self._targets(a, ids):
            if t not in ts:
                ts.append(t)
        if any(t not in list(self.song.tracks) for t in ts):
            raise OpError(L("Returns und der Main lassen sich nicht gruppieren"))
        if any(t.group_track != ts[0].group_track for t in ts):
            raise OpError(L("Die Spuren liegen in verschiedenen Gruppen"))
        self._group = (ts, a.get("name") or "")
        return L("Gruppe aus %s") % (self._names(ts) if len(ts) < 6 else L("%d Spuren") % len(ts))

    @staticmethod
    def _plug_outs(channels):
        """The outputs of plug-ins among the channels of a track; "Pre FX", "Post FX" and "Post Mixer" are Live's own taps."""
        own = ("pre fx", "post fx", "post mixer")
        return [x.display_name for x in channels if x.display_name.split(" | ")[-1].lower() not in own and "-" in x.display_name]

    def _device_names(self, devices):
        out = []
        for d in devices:
            out.append(d.name)
            for c in getattr(d, "chains", None) or ():
                out += self._device_names(c.devices)
        return out

    def op_split_outputs(self, a, ids):
        """One audio track for each output of a plug-in, fed by it. The plug-in's own track keeps its main output."""
        ts = self._targets(a, ids)
        if len(ts) != 1:
            raise OpError(L("Bitte genau eine Spur mit dem Plugin nennen"))
        t = ts[0]
        plugs = sorted(self._device_names(t.devices), key=len, reverse=True)
        if not plugs:
            raise OpError(L("Auf %s ist kein Plugin") % t.name)
        song, at, made, names = self.song, self._index(t) + 1, [], []

        def short(full):
            last = full.split(" | ")[-1]
            plug = next((p for p in plugs if last.endswith("-" + p)), None)
            return last[:-len(plug) - 1] if plug else last.rsplit("-", 1)[0]
        try:
            n = song.create_audio_track(at) or song.tracks[at]
            made.append(n)
            sorry = L("%s bietet Live keine einzelnen Ausgänge an. Bei manchen Plugins müssen sie erst im Plugin selbst eingeschaltet werden") % t.name
            seen = []

            def ready(offered):  # a plug-in that was just loaded names its outputs a little later: wait until the list rests
                now = self._plug_outs(offered)
                seen.append(now)
                rests = len(seen) > 8 and all(x == now for x in seen[-8:])
                return [x for x in offered if x.display_name == now[0]][:1] if now and rests else []
            yield from self._listen_to(n, t, ready, sorry, 12.0)
            outs = self._plug_outs(n.available_input_routing_channels)
            if a.get("device"):
                outs = [x for x in outs if norm(a["device"]) in norm(x.split("-", 1)[-1]) or norm(a["device"]) in norm(x)]
            if a.get("chain"):
                want = [x.strip() for x in str(a["chain"]).split(",") if x.strip()]
                every, outs = outs, []
                for w in want:
                    hit = [x for x in every if norm(short(x)) == norm(w)]
                    if len(hit) != 1:
                        raise OpError(L("%s '%s' nicht gefunden. Vorhanden: %s") % (L("Ausgang"), w, ", ".join(short(x) for x in every)))
                    outs += [hit[0]] if hit[0] not in outs else []
            if not outs:
                raise OpError(sorry)
            if len(set(outs)) != len(outs):
                raise OpError(L("Mehrere Ausgänge von %s heißen gleich, ich kann sie nicht unterscheiden") % t.name)
            if len(outs) > 32:
                raise OpError(L("%d Ausgänge sind zu viele für eigene Spuren, höchstens 32. Nenn mir die gewünschten, zum Beispiel %s") % (len(outs), ", ".join(short(x) for x in outs[:3])))
            for k, out in enumerate(outs):
                if k:
                    n = song.create_audio_track(at + k) or song.tracks[at + k]
                    made.append(n)
                n = made[k]
                n.name, n.color = short(out), t.color
                yield from self._listen_to(n, t, lambda offered, out=out: [x for x in offered if x.display_name == out], sorry)
                n.current_monitoring_state, n.arm = 0, True
        except Exception:
            for n in reversed(made):
                song.delete_track(self._index(n))
            raise
        for n in made:
            ids["N%d" % sum(1 for k in ids if k.startswith("N"))] = n
        song.view.selected_track = made[0]
        self._wish_group([t] + made, a.get("name") or t.name, a)
        return L("%d Audiospuren für die Ausgänge von %s angelegt: %s. Die neuen Spuren sind scharf. %s behält den Hauptausgang; klingt etwas doppelt, zieh dort den Fader herunter") % (len(made), t.name, self._names(made), t.name)

    def op_edit_chain(self, a, ids):
        out = []
        for t in self._targets(a, ids):
            c, pad = self._chain(t, a.get("chain") or a.get("pad"), a.get("device"))
            said = []
            if a.get("db") is not None or a.get("change_db") is not None:
                said.append(self._set_db(c.mixer_device.volume, a))
            if a.get("pan") is not None:
                v = max(-50.0, min(50.0, float(a["pan"])))
                c.mixer_device.panning.value = v / 50.0
                said.append(L("Panorama %s") % (L("Mitte") if v == 0 else "%d %s" % (abs(v), L("links") if v < 0 else L("rechts"))))
            for key, on, off in (("mute", L("stumm"), L("nicht mehr stumm")), ("solo", L("auf Solo"), L("nicht mehr auf Solo"))):
                if a.get(key) is not None:
                    setattr(pad or c, key, bool(a[key]))
                    said.append(on if a[key] else off)
            if a.get("choke") is not None:
                if pad is None or not 0 <= int(a["choke"]) <= 16:
                    raise OpError(L("Choke-Gruppen 1 bis 16 gibt es nur bei Drum-Pads, 0 schaltet sie aus"))
                for x in pad.chains:
                    x.choke_group = int(a["choke"])
                said.append(L("Choke-Gruppe %s") % (int(a["choke"]) or L("aus")))
            label = c.name
            if a.get("name"):
                c.name = a["name"]
                said.append(L("heißt jetzt %s") % c.name)
            if not said:
                raise OpError(L("Was soll ich an %s ändern?") % label)
            out.append("%s, %s: %s" % (t.name, label, ", ".join(said)))
        return "\n".join(out)

    def op_add_chain(self, a, ids):
        out = []
        for t in self._targets(a, ids):
            rack = self._rack(t, a.get("device"))
            if getattr(rack, "can_have_drum_pads", False):
                raise OpError(L("Im Drum Rack entstehen Ketten, wenn ein Sound auf ein Pad geladen wird"))
            n = len(rack.chains)
            rack.insert_chain()
            if len(rack.chains) <= n:
                raise OpError(L("Live hat keine Kette angelegt"))
            if a.get("name"):
                rack.chains[-1].name = a["name"]
            out.append(L("%s: Kette %s in %s angelegt") % (t.name, rack.chains[-1].name, rack.name))
        return "\n".join(out)

    def op_rack(self, a, ids):
        mode, out = a.get("mode"), []
        for t in self._targets(a, ids):
            r = self._rack(t, a.get("device"))
            if mode == "add_macro":
                r.add_macro()
                text = L("%d Makros sichtbar") % r.visible_macro_count
            elif mode == "remove_macro":
                r.remove_macro()
                text = L("%d Makros sichtbar") % r.visible_macro_count
            elif mode == "randomize":
                if not r.has_macro_mappings:
                    raise OpError(L("Bei %s ist noch kein Makro zugewiesen") % r.name)
                r.randomize_macros()
                text = L("Makros zufällig gestellt")
            elif mode == "store_variation":
                r.store_variation()
                text = L("Variation %d gespeichert") % r.variation_count
            elif mode == "recall_variation":
                i = int(a.get("number") or 0) - 1
                if not 0 <= i < r.variation_count:
                    raise OpError(L("%s hat %d Variationen") % (r.name, r.variation_count))
                r.selected_variation_index = i
                r.recall_selected_variation()
                text = L("Variation %d aufgerufen") % (i + 1)
            else:
                raise OpError(L("Das kann ich mit einem Rack nicht"))
            out.append("%s, %s: %s" % (t.name, r.name, text))
        return "\n".join(out)
