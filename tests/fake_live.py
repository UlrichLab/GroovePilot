"""Small stand-in for Live's object model, for tests without Ableton."""
import copy, math
import sys, os
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "ableton", "GroovePilot"))


class Obj(object):
    def __init__(self, **k): self.__dict__.update(k)


class Param(object):
    is_enabled = True
    def __init__(self, name, value, lo=0.0, hi=1.0, show=None, items=None):
        self.name, self._v, self.min, self.max = name, value, lo, hi
        self._show, self.value_items, self.is_quantized = show, items or [], bool(items)
        self.gesture, self.auto = False, {}
        Param.all.append(self)
    all = []
    def follow(self, pos):
        past = [t for t in self.auto if t <= pos]
        if past: self._v = self.auto[max(past)]
    @property
    def value(self): return self._v
    @value.setter
    def value(self, v):
        assert self.min - 1e-9 <= v <= self.max + 1e-9, v
        self._v = v
        if self.gesture and Song.now.record_mode and Song.now.is_playing and Song.now.session_automation_record:
            self.auto[Song.now._pos] = v
    def begin_gesture(self): self.gesture = True
    def end_gesture(self): self.gesture = False
    def str_for_value(self, v):
        return self.value_items[int(v - self.min)] if self.is_quantized else self._show(v)


def db(v): return "-inf dB" if v <= 0 else "%.1f dB" % (6 + 40 * (v - 1) if v > .4 else -18 - 52 * (1 - v / .4))
def hz(v):
    f = 20 * 1000 ** v
    return "%.2f kHz" % (f / 1000) if f >= 1000 else "%.1f Hz" % f


DEVICES = {
    "EQ Eight": lambda: [Param("Device On", 1, 0, 1, items=["Off", "On"])] + [p for n in range(1, 9) for c in "AB" for p in (
        Param("%d Filter On %s" % (n, c), int(n < 3), 0, 1, items=["Off", "On"]), Param("%d Filter Type %s" % (n, c), 1, 0, 3, items=["Low Cut 48dB", "Low Cut 12dB", "Bell", "High Shelf"]),
        Param("%d Frequency %s" % (n, c), .3, show=hz), Param("%d Gain %s" % (n, c), 0, -15, 15, show=lambda v: "%.2f dB" % v))],
    "Compressor": lambda: [Param("Device On", 1, 0, 1, items=["Off", "On"]), Param("Threshold", .8, show=db), Param("Ratio", .5, show=lambda v: "%.2f : 1" % (1 + 9 * v)), Param("Attack", .3, show=lambda v: "%.2f ms" % (1000 ** v))],
    "Simpler": lambda: [Param("Device On", 1, 0, 1, items=["Off", "On"]), Param("Volume", .8, show=db)], "Drum Rack": None, "Instrument Rack": None,
    "Reverb": lambda: [Param("Device On", 1, 0, 1, items=["Off", "On"]), Param("Decay Time", .5, show=lambda v: "%.2f s" % (.2 + 10 * v)), Param("Dry/Wet", .5, show=lambda v: "%.0f %%" % (v * 100))],
}


class Shy(Param):
    """Shows only the text of the current value, one tick late, as some plug-ins do."""
    shown = None
    def str_for_value(self, v): return self._show(self.shown if self.shown is not None else self._v)


class Clip(object):
    offset = 0.0
    is_arrangement_clip, muted, looping, warping, warp_mode, color, groove = True, False, True, True, 0, 0, None
    available_warp_modes = [0, 1, 2, 3, 4, 6]
    def __init__(self, name, audio, start=0.0, length=16.0):
        self.name, self.is_audio_clip, self.pitch_coarse, self.gain, self.q = name, audio, 0, .4, None
        self.start_time, self.end_time = float(start), float(start + length)
        self.loop_start, self.loop_end, self.doubled = 0.0, length, 0
        self.start_marker, self.end_marker, self.is_playing = 0.0, length, False
        self.notes = [Obj(pitch=p, start_time=float(p == 64), duration=1.0, velocity=100.0, probability=1.0, note_id=i) for i, p in enumerate((60, 64))]
    length = property(lambda s: s.end_time - s.start_time)
    gain_display_string = property(lambda s: db(s.gain))
    def quantize(self, g, a): self.q = (g, a)
    def duplicate_loop(self): self.doubled += 1
    def get_all_notes_extended(self): return self.notes
    def apply_note_modifications(self, n): self.notes = n
    def add_new_notes(self, ns): self.notes = self.notes + [Obj(**dict(dict(probability=1.0, note_id=1000 + len(self.notes) + i), **n)) for i, n in enumerate(ns)]
    def remove_notes_extended(self, p, span, t, n): self.notes = [x for x in self.notes if not t <= x.start_time < t + n]
    def remove_notes_by_id(self, ids): self.notes = [x for x in self.notes if x.note_id not in ids]
    def fire(self): self.is_playing = True


class Slot(object):
    clip, recorded = None, None
    has_clip = property(lambda s: s.clip is not None)
    def create_clip(self, n):
        self.clip = Clip("", False, 0, n); self.clip.is_arrangement_clip, self.clip.notes = False, []
    def create_audio_clip(self, path): self.clip = Clip(path.split("/")[-1], True, 0, 4); self.clip.is_arrangement_clip = False
    def delete_clip(self): self.clip = None
    def fire(self, record_length=None):
        if self.clip: self.clip.fire()
        else: self.recorded = record_length or -1


class Scene(object):
    def __init__(self, song, name=""): self.song, self.name, self.color, self.tempo, self.fired = song, name, 0, 120, False
    def fire(self): self.fired = True


class Chain(object):
    def __init__(self, name, *devices):
        self.name, self.mute, self.solo, self.choke_group = name, False, False, 0
        self.devices = [device(n) for n in devices]
        self.mixer_device = Obj(volume=Param("Chain Volume", .85, show=db), panning=Param("Chain Pan", 0., -1., 1., show=lambda v: "C"))
    def insert_device(self, n):
        if n not in DEVICES: raise RuntimeError("unknown device")
        self.devices.append(device(n))


class Rack(object):
    can_have_chains, has_macro_mappings, visible_macro_count, variation_count, selected_variation_index = True, True, 8, 0, 0
    def __init__(self, name, pads=None):
        self.name, self.chains, self.view = name, [], Obj(selected_drum_pad=None)
        self.parameters = [Param("Device On", 1, 0, 1, items=["Off", "On"])] + [Param("Macro %d" % i, 0., show=lambda v: "%d" % (v * 127)) for i in range(1, 9)]
        if pads is not None:
            self.can_have_drum_pads = True
            self.drum_pads = []
            for n in range(128):
                p = Obj(note=n, name=pads.get(n, ""), chains=[Chain(pads[n], "Simpler")] if n in pads else [], mute=False, solo=False)
                p.delete_all_chains = lambda p=p: p.chains.clear()
                self.drum_pads.append(p)
            self.chains = [p.chains[0] for p in self.drum_pads if p.chains]
    def layer(self, note, name):
        c = Chain(name, "Simpler")
        self.drum_pads[note].chains.append(c); self.chains.append(c)
    def insert_chain(self): self.chains.append(Chain("Chain"))
    def add_macro(self): self.visible_macro_count += 1
    def remove_macro(self): self.visible_macro_count -= 1
    def randomize_macros(self): pass
    def store_variation(self): self.variation_count += 1
    def recall_selected_variation(self): pass


KIT = {36: "Kick 909", 38: "Snare 909", 39: "Clap 909", 42: "Closed Hat", 46: "Open Hat"}
def device(name):
    if name in ("Drum Rack", "909 Core Kit", "808 Core Kit"): return Rack(name, KIT if "Kit" in name else {})
    if name in ("Instrument Rack", "Audio Effect Rack", "MIDI Effect Rack"): return Rack(name)
    return Obj(name=name, parameters=DEVICES.get(name, DEVICES["Reverb"])())


class Track(object):
    is_foldable = False
    def __init__(self, song, name, kind="audio", group=None, devices=()):
        self._song, self.name, self.color, self.group_track = song, name, 0, group
        self.mute = self.solo = self.arm = False
        self.is_foldable, self.has_midi_input, self.can_be_armed = kind == "group", kind == "midi", kind in ("audio", "midi")
        self.devices = []
        for d in devices: self.insert_device(d)
        self.mixer_device = Obj(volume=Param("Track Volume", .85, show=db), panning=Param("Track Panning", 0., -1., 1., show=lambda v: "C"),
                                sends=[Param("Send", 0., show=db) for _ in range(2)])
        self._clips = [Clip(name + " clip", kind == "audio")] if kind in ("audio", "midi") else None
        self.clip_slots = [Slot() for _ in range(4)]
        self.has_audio_output, self.has_audio_input = True, kind == "audio"
        self.output_meter_left = self.output_meter_right = self.input_meter_left = self.input_meter_right = .85
        self.current_monitoring_state, self.take_lanes = 1, []
        self.view = Obj(is_collapsed=False)
        self.available_input_routing_types = [Obj(display_name=n) for n in ("All Ins", "Ext. In", "No Input")]
        self.input_routing_type = self.available_input_routing_types[0]
        self.available_output_routing_types = [Obj(display_name=n) for n in ("Main", "Sends Only", "DRUMS")]
        self.output_routing_type = self.available_output_routing_types[0]
    @property
    def arrangement_clips(self):
        if self._clips is None: raise RuntimeError("Main, Group and Return Tracks have no arrangement clips")
        return self._clips
    @arrangement_clips.setter
    def arrangement_clips(self, v): self._clips = v
    def insert_device(self, name):
        if name not in DEVICES: raise RuntimeError("unknown device")
        self.devices.append(device(name))
    def delete_device(self, i): del self.devices[i]
    @property
    def available_input_routing_channels(self):
        source = next((t for t in self._song.tracks if t.name == self.input_routing_type.display_name), None)
        if source is not None:
            chains = ["%s | %s | %s" % (d.name, x, p) for d in source.devices for c in getattr(d, "chains", []) for x in (c.name, c.name + " | " + c.name + " | Sample") for p in ("Pre FX", "Post FX", "Post Mixer")]
            chains += ["%s-%s" % (o, d.name) for d in source.devices for o in getattr(d, "outs", ())]
            return [Obj(display_name=n) for n in ["Pre FX", "Post FX", "Post Mixer"] + (chains if self._song.taps else [])]
        return [Obj(display_name=n) for n in (("1", "2", "3", "4", "1/2", "3/4") if self.input_routing_type.display_name == "Ext. In" else ("All Channels",))]
    def create_take_lane(self): self.take_lanes.append(Obj(name="Take"))
    def _clear(self, s, e):
        """Like Live: whatever is in the way is cut or removed, the source clip included."""
        for c in list(self.arrangement_clips):
            if c.start_time < e and c.end_time > s:
                if s <= c.start_time and e >= c.end_time: self.arrangement_clips.remove(c)
                elif c.start_time < s: c.end_time = s
                else: c.offset += e - c.start_time; c.start_time = e
    def _insert(self, c):
        self.arrangement_clips = sorted(self.arrangement_clips + [c], key=lambda x: x.start_time); return c
    def duplicate_clip_to_arrangement(self, clip, t):
        n = copy.copy(clip); n.start_time, n.end_time = t, t + clip.length
        self._clear(n.start_time, n.end_time); return self._insert(n)
    def create_midi_clip(self, t, n): self._clear(t, t + n); return self._insert(Clip("", False, t, n))
    def create_audio_clip(self, path, t): self._clear(t, t + 8); return self._insert(Clip(path.split("/")[-1], True, t, 8))
    def stop_all_clips(self):
        for s in self.clip_slots:
            if s.clip: s.clip.is_playing = False
    def delete_clip(self, c): self.arrangement_clips.remove(c)


class Song(object):
    tempo, is_playing, metronome, loop, record_mode = 124.0, False, False, False, False
    signature_numerator = signature_denominator = 4
    loop_start, loop_length, _pos, _next = 0.0, 16.0, 0.0, None
    punch_in = punch_out = arrangement_overdub = False
    can_capture_midi, captured, midi_recording_quantization, groove_amount = True, 0, 0, 1.0
    open_steps = 0
    # As in Live, a new position only counts from the next tick on.
    @property
    def current_song_time(self): return self._pos
    @current_song_time.setter
    def current_song_time(self, v): self._next = v
    def tick(self):
        assert self.open_steps == 0, "undo step left open"
        for p in Param.all:
            if isinstance(p, Shy): p.shown = p._v
        if self._next is not None: self._pos, self._next = self._next, None
        elif self.is_playing: self._pos += self.tempo / 60 * .02
        if not self.is_playing:
            for p in Param.all: p.follow(self._pos)
    last_event_time = property(lambda s: max([c.end_time for t in s.tracks for c in (t._clips or [])] or [0]))
    can_jump_to_next_cue = property(lambda s: any(c.time > s._pos for c in s.cue_points))
    can_jump_to_prev_cue = property(lambda s: any(c.time < s._pos for c in s.cue_points))
    def jump_to_next_cue(self): self._next = min(c.time for c in self.cue_points if c.time > self._pos)
    def jump_to_prev_cue(self): self._next = max(c.time for c in self.cue_points if c.time < self._pos)
    def set_or_delete_cue(self):
        hit = [c for c in self.cue_points if c.time == self._pos]
        if hit: self.cue_points.remove(hit[0])
        else: self.cue(str(len(self.cue_points) + 1), self._pos)
    def cue(self, name, t):
        c = Obj(name=name, time=t); c.jump = lambda: setattr(self, "current_song_time", t); self.cue_points.append(c)
    def capture_midi(self): self.captured += 1
    can_undo = can_redo = True
    session_automation_record = session_record = False
    scale_mode, scale_name, root_note, scale_intervals, back_to_arranger = True, "Minor", 9, [0, 2, 3, 5, 7, 8, 10], False
    def create_scene(self, i):
        x = Scene(self); self.scenes.insert(len(self.scenes) if i < 0 else i, x)
        for t in self.tracks: t.clip_slots.insert(len(t.clip_slots) if i < 0 else i, Slot())
        return x
    def duplicate_scene(self, i): self.create_scene(i + 1).name = self.scenes[i].name
    def delete_scene(self, i):
        del self.scenes[i]
        for t in self.tracks: del t.clip_slots[i]
    def stop_all_clips(self): [t.stop_all_clips() for t in self.tracks]
    def __init__(self):
        Song.now = self; Param.all.clear()
        g = Track(self, "DRUMS", "group")
        self.tracks = [g, Track(self, "Kick", group=g, devices=["EQ Eight"]), Track(self, "Snare", group=g, devices=["Compressor"]), Track(self, "Hi-Hats", group=g),
                       Track(self, "Bass", "midi", devices=["EQ Eight", "Compressor"]), Track(self, "Lead Vocal", devices=["EQ Eight", "Compressor"]), Track(self, "Backing Vocals"), Track(self, "Pad", "midi")]
        self.return_tracks = [Track(self, "A-Reverb", "return", devices=["Reverb"]), Track(self, "B-Delay", "return")]
        self.master_track = Track(self, "Main", "main")
        self.view = Obj(detail_clip=self.tracks[4].arrangement_clips[0], selected_track=self.tracks[5])
        self.view.select_device = lambda d: None
        self.scenes = [Scene(self, n) for n in ("Intro", "Strophe", "", "")]
        self.groove_pool = Obj(grooves=[Obj(name="MPC 16 Swing 57"), Obj(name="Logic 8 Swing")])
        self.cue_points, self.undos, self.steps = [], 0, 0
    def begin_undo_step(self): self.steps += 1; self.open_steps += 1
    def end_undo_step(self): self.open_steps -= 1
    def undo(self): self.undos += 1
    def redo(self): self.undos -= 1
    visible_tracks = property(lambda s: [t for t in s.tracks if t.group_track is None or not getattr(t.group_track, "fold_state", 0)])
    taps = True  # whether chains of racks are offered as inputs
    def _new(self, kind, lst, i=-1):
        t = Track(self, "New", kind); lst.insert(len(lst) if i < 0 else i, t)
        if t._clips: t._clips = []  # a new track is empty in Live too
        t.available_input_routing_types = t.available_input_routing_types + [Obj(display_name=x.name) for x in self.tracks if x is not t]
        return t
    def create_audio_track(self, i): return self._new("audio", self.tracks, i)
    def create_midi_track(self, i): return self._new("midi", self.tracks)
    def create_return_track(self): return self._new("return", self.return_tracks)
    def delete_track(self, i): del self.tracks[i]
    def duplicate_track(self, i): self.tracks.insert(i + 1, Track(self, self.tracks[i].name))
    start_time = stopped_at = 0.0
    def continue_playing(self): self.is_playing, self._pos, self._next = True, self.stopped_at, None
    def start_playing(self): self.is_playing, self._pos, self._next = True, self.start_time, None
    def stop_playing(self): self.is_playing, self.stopped_at = False, self._pos


OUTS = {"Digitakt II": ["Track %d" % i for i in range(1, 17)] + ["Input"], "Digitone": ["Track %d" % i for i in range(1, 5)] + ["Input"]}  # as Live lists them


class Browser(object):
    def __init__(self, song):
        leaf = lambda n: Obj(name=n, is_loadable=True, is_folder=False, children=[])
        self._song = song
        self.plugins = Obj(children=[Obj(name="VST3", is_loadable=False, is_folder=True, children=[leaf("Pro-Q 4"), leaf("Pro-C 2"), leaf("Serum 2"), leaf("ValhallaRoom")])])
        file = lambda n, u: Obj(name=n, is_loadable=True, is_folder=False, children=[], uri=u)
        group = lambda n, *c: Obj(name=n, is_loadable=False, is_folder=True, children=list(c))
        self.sounds = group("Sounds", group("Pad", *[file(n + ".adg", "query:Sounds#Pad") for n in ("Warm Pad", "Warm Analog Pad", "Dark Pad")]), group("Bass", *[file(n + ".adg", "query:Sounds#Bass") for n in ("Deep Sub Bass", "Reese Bass", "808 Bass")]),
                            group("Synth Lead", file("Pluck Lead.adg", "query:Sounds#Lead"), file("Soft Pluck.adg", "query:Sounds#Lead")), group("Piano & Keys", file("Grand Piano.adg", "query:Sounds#Piano")))
        self.drums = group("Drums", file("909 Core Kit.adg", "query:Drums#909"), file("808 Core Kit.adg", "query:Drums#808"))
        racks = lambda k, d, *n: group(k, group(d, *[file(x + ".adg", "query:UserLibrary#x") for x in n]))
        self.user_library = group("User Library", group("Presets", group("Audio Effects", racks("Audio Effect Rack", "PlugShelf", "Groove Probe")), group("Instruments", racks("Instrument Rack", "PlugShelf Instruments", "Groove Synth"))))
        self.samples = group("Samples", *[file(n + ".wav", "query:Samples#x") for n in ("Kick 808", "Clap 808", "Snare Tight", "Shaker Loop 120", "Drum Loop 124", "Vinyl Noise", "Riser Long")])
    def load_item(self, item):
        t = self._song.view.selected_track; name = item.name.rsplit(".", 1)[0]
        rack = next((d for d in t.devices if getattr(d, "can_have_drum_pads", False)), None)
        if item.name.endswith(".wav"):
            if rack and rack.view.selected_drum_pad: rack.view.selected_drum_pad.chains[:] = [Chain(name, "Simpler")]; rack.view.selected_drum_pad = None; return
            d = device("Simpler"); d.name = name; d.sample = Obj(file_path="/x/" + item.name); t.devices.append(d); return
        d = device(name); d.name = name
        if name in OUTS: d.outs = OUTS[name]
        if item.name.endswith(".adg"): t.devices = [x for x in t.devices if x.name in ("EQ Eight", "Compressor", "Utility", "Saturator", "Auto Filter", "Auto Pan")]; t.devices.insert(0, d)
        else: t.devices.append(d)
    def preview_item(self, item): self.previewed = item.name
    def stop_preview(self): self.previewed = None


class View(object):
    NavDirection = Obj(up=0, down=1, left=2, right=3)
    def __init__(self): self.shown, self.focused_document_view, self.zooms = {"Browser", "Detail"}, "Session", []
    def show_view(self, n): self.shown.add(n)
    def hide_view(self, n): self.shown.discard(n)
    def focus_view(self, n):
        if n in ("Session", "Arranger"): self.focused_document_view = n
    def zoom_view(self, d, n, all_): self.zooms.append((d, all_))


def make():
    from ops import Engine
    song = Song()
    e = Engine(lambda: song, Obj(browser=Browser(song), view=View()))
    e.index_plugins_step(1); e.index_plugins_step(1)
    return song, e


if __name__ == "__main__":  # runs the real bridge against the fake set
    import time
    from bridge import Bridge
    song, e = make()
    b = Bridge(e.handle, print, sys.argv[1])
    print("fake Live on", b.port, flush=True)
    while True:
        song.tick(); b.poll(); time.sleep(.01)
