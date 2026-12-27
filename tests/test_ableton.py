import json, os, socket, sys, tempfile, unittest
sys.path.insert(0, os.path.dirname(__file__))
import fake_live
from bridge import Bridge
from ops import number


class Ops(unittest.TestCase):
    def setUp(self): self.song, self.e = fake_live.make()
    def run_(self, *actions, **k):
        r = self.e.handle(dict(cmd="run", actions=list(actions), **k))
        while not isinstance(r, dict):
            try: next(r)
            except StopIteration as stop: r = stop.value
            self.song.tick()
        return r
    def spans(self, i): return [(c.name, c.start_time, c.end_time) for c in self.song.tracks[i].arrangement_clips]
    def ok(self, *actions, **k):
        r = self.run_(*actions, **k); self.assertTrue(r["ok"], r); return r

    def test_number(self):
        self.assertEqual([number(x) for x in ("1.20 kHz", "250 ms", "4.00 : 1", "−6,5 dB", "Bell")], [1200, .25, 4, -6.5, None])

    def content(self, i, lo, hi, own):
        """What sounds on a track between two beats: (start, end, place inside the source clip)."""
        return [(c.start_time, c.end_time, c.offset) for c in self.song.tracks[i].arrangement_clips if lo <= c.start_time < hi and c.name == own]

    def test_loop_from_scene(self):
        for i, n in ((4, 8), (7, 16)): sl = self.song.tracks[i].clip_slots[1]; sl.create_clip(n); sl.clip.name = "L%d" % i
        before = self.spans(4), self.spans(7)
        m = {t["id"]: t for t in self.e.handle({"cmd": "material"})["tracks"]}
        self.assertEqual(m["4"]["slots"], [{"scene": 2, "name": "L4", "playing": False, "warp": True, "bars": 2.0}]); self.assertNotIn("0", m)
        r = self.ok({"op": "arrange_loop", "scene": 2, "bars": 4, "at_bar": 9, "song_bars": 12, "parts": [{"track": "4", "spans": [[0, 4, 0], [8, 3, 0]]}, {"track": "7", "spans": [[2, 4, 2], [6, 6, 0]]}]})
        self.assertEqual(r["done"], ["Arrangement ab Takt 9: 8 Clips auf 2 Spuren, 12 Takte"])
        self.assertEqual(self.content(4, 32, 999, "L4"), [(32, 40, 0), (40, 48, 0), (64, 72, 0), (72, 76, 0)])
        self.assertEqual(self.content(7, 32, 999, "L7"), [(40, 48, 8), (48, 56, 0), (56, 72, 0), (72, 80, 0)])
        self.assertEqual((self.spans(4)[0], self.spans(7)[0]), (before[0][0], before[1][0]))

    def test_loop_from_bars(self):
        t = self.song.tracks[4]; t.arrangement_clips = [fake_live.Clip("lang", False, 0, 48), fake_live.Clip("kurz", False, 48, 4)]
        self.ok({"op": "arrange_loop", "bar": 5, "bars": 4, "at_bar": 17, "song_bars": 8, "parts": [{"track": "4", "spans": [[0, 8, 0]]}]})
        self.assertEqual(self.content(4, 64, 999, "lang"), [(64, 80, 16), (80, 96, 16)])
        self.assertEqual(self.spans(4)[:2], [("lang", 0, 48), ("kurz", 48, 52)]); self.assertEqual(len(self.spans(4)), 4)
        old = self.spans(4)
        self.assertIn("überschreiben", self.run_({"op": "arrange_loop", "bar": 5, "bars": 4, "at_bar": 9, "song_bars": 8, "parts": [{"track": "4", "spans": [[0, 8, 0]]}]})["error"])
        keep, n = t.duplicate_clip_to_arrangement, []
        def fail(c, at):
            n.append(at)
            if len(n) > 4: raise RuntimeError("Live")
            return keep(c, at)
        t.duplicate_clip_to_arrangement = fail
        self.assertFalse(self.run_({"op": "arrange_loop", "bar": 5, "bars": 4, "at_bar": 33, "song_bars": 8, "parts": [{"track": "4", "spans": [[0, 8, 0]]}]})["ok"])
        self.assertEqual(self.spans(4), old)

    def test_notes(self):
        self.ok({"op": "write_notes", "tracks": ["7"], "at_bar": 5, "chords": ["Am7", "F", "G/B"], "name": "A"})
        c = self.song.tracks[7].arrangement_clips[-1]
        self.assertEqual((c.name, c.start_time, c.end_time), ("A", 16, 28))
        new = [n for n in c.notes if n.note_id >= 1000]
        self.assertEqual(sorted(n.pitch % 12 for n in new if n.start_time == 0), [0, 4, 7, 9])
        self.assertEqual(min(n.pitch for n in new if n.start_time == 8), 47)
        self.ok({"op": "write_notes", "tracks": ["7"], "at_bar": 6, "bars": 1, "notes": [{"pitch": "C1", "at": 0, "beats": 1}], "overwrite": True})
        self.assertEqual([(n.pitch, n.start_time) for n in c.notes if 4 <= n.start_time < 8], [(36, 4)])
        self.assertFalse(self.run_({"op": "write_notes", "tracks": ["1"], "chords": ["C"]})["ok"])
        self.assertFalse(self.run_({"op": "write_notes", "tracks": ["7"], "at_bar": 5, "chords": ["Xy"]})["ok"])
        self.ok({"op": "edit_notes", "tracks": ["7"], "at_bar": 5, "pitch": "C1", "mode": "velocity", "number": 40})
        self.assertEqual([n.velocity for n in c.notes if n.pitch == 36], [40])
        self.ok({"op": "edit_notes", "tracks": ["7"], "at_bar": 5, "bar": 6, "mode": "delete"})
        self.assertFalse([n for n in c.notes if 4 <= n.start_time < 8])

    def test_drums_and_racks(self):
        self.ok({"op": "load_sound", "tracks": ["7"], "name": "909", "kind_of_sound": "kit"})
        self.ok({"op": "write_notes", "tracks": ["7"], "scene": 3, "bars": 1, "drums": [{"sound": "Kick", "steps": "x..."}, {"sound": "hat", "steps": "..x."}]})
        self.assertEqual([(n.pitch, n.start_time) for n in sorted(self.song.tracks[7].clip_slots[2].clip.notes, key=lambda n: n.start_time)[:3]], [(36, 0), (42, .5), (36, 1)])
        self.assertIn("kein Pad", self.run_({"op": "write_notes", "tracks": ["7"], "scene": 4, "drums": [{"sound": "cowbell", "steps": "x"}]})["error"])
        self.ok({"op": "edit_chain", "tracks": ["7"], "chain": "snare", "db": -6, "choke": 3})
        self.ok({"op": "load_sound", "tracks": ["7"], "pad": "clap", "name": "clap 808", "kind_of_sound": "sample"})
        pads = self.song.tracks[7].devices[0].drum_pads
        self.assertEqual((pads[38].chains[0].choke_group, pads[39].chains[0].name), (3, "Clap 808"))
        self.ok({"op": "insert_device", "tracks": ["4"], "device": "Instrument Rack"}, {"op": "add_chain", "tracks": ["4"], "name": "Sub"}, {"op": "insert_device", "tracks": ["4"], "chain": "Sub", "device": "Compressor"},
                {"op": "param", "tracks": ["4"], "chain": "Sub", "device": "Compressor", "param": "Threshold", "value": "-20 dB"}, {"op": "rack", "tracks": ["4"], "mode": "store_variation"})

    def test_sounds(self):
        self.assertIn("Dark Pad", self.ok({"op": "browse", "name": "pad", "kind_of_sound": "preset"})["done"][0])
        self.ok({"op": "load_sound", "tracks": ["7"], "number": 2}); self.ok({"op": "load_sound", "tracks": ["7"], "mode": "next"})
        self.assertFalse(self.run_({"op": "load_sound", "tracks": ["5"], "name": "warm pad"})["ok"])
        n = len(self.song.tracks)
        self.ok({"op": "load_sound", "tracks": ["6"], "name": "drum loop", "kind_of_sound": "sample", "at_bar": 9})
        self.assertEqual((len(self.song.tracks), self.spans(6)[-1][1]), (n, 32))
        self.assertFalse(self.run_({"op": "load_sound", "tracks": ["6"], "name": "xylo"})["ok"])

    def test_chains(self):
        fx = {"op": "load_rack", "path": "Presets/Audio Effects/Audio Effect Rack/PlugShelf/Groove Probe.adg", "name": "Groove Probe", "plugins": "Pro-Q 4 > Pro-C 2"}
        synth = {"op": "load_rack", "path": "Presets/Instruments/Instrument Rack/PlugShelf Instruments/Groove Synth.adg", "name": "Groove Synth", "instrument": True}
        n = len(self.song.tracks[5].devices)
        self.assertIn("Pro-Q 4 > Pro-C 2", self.ok(dict(fx, tracks=["5"], skipped=["Serum 2"]))["done"][0])
        self.assertEqual(len(self.song.tracks[5].devices), n + 1); self.assertIn("Groove Probe", [d.name for d in self.song.tracks[5].devices])
        self.assertFalse(self.run_(dict(fx, tracks=["5", "6"]))["ok"])
        self.assertIn("MIDI-Spur", self.run_(dict(synth, tracks=["5"]))["error"])

    def test_split_pads(self):
        t = self.song.tracks[7]; t.devices.insert(0, fake_live.device("909 Core Kit")); n = len(self.song.tracks)
        self.song.taps = False
        self.assertIn("nicht als Eingang", self.run_({"op": "split_pads", "tracks": ["7"]})["error"]); self.assertEqual((len(self.song.tracks), t.output_routing_type.display_name), (n, "Main"))
        self.song.taps = True
        self.assertIn("5 Audiospuren", self.ok({"op": "split_pads", "tracks": ["7"]}, {"op": "volume", "tracks": ["N0"], "db": -6})["done"][0])
        new = self.song.tracks[8:13]
        self.assertEqual([x.name for x in new], ["Kick 909", "Snare 909", "Clap 909", "Closed Hat", "Open Hat"])
        self.assertEqual({(x.input_routing_type.display_name, x.current_monitoring_state) for x in new}, {(t.name, 0)})
        self.assertEqual([x.input_routing_channel.display_name for x in new], ["909 Core Kit | GP%02d | Post Mixer" % i for i in range(1, 6)])  # the stand-in keeps the name it had then
        self.assertEqual([c.name for c in t.devices[0].chains], [x.name for x in new])
        self.assertEqual(t.output_routing_type.display_name, "Sends Only")
        self.assertFalse(self.run_({"op": "split_pads", "tracks": ["5"]})["ok"])

    def test_split_pads_of_one_name(self):
        t = self.song.tracks[7]; t.devices.insert(0, fake_live.device("909 Core Kit"))
        for c in t.devices[0].chains[:3]: c.name = "Snare Drum"
        self.ok({"op": "split_pads", "tracks": ["7"]}); new = self.song.tracks[8:13]
        self.assertEqual([x.name for x in new[:4]], ["Snare Drum", "Snare Drum 2", "Snare Drum 3", "Closed Hat"])
        self.assertEqual(len({x.input_routing_channel.display_name for x in new}), 5); self.assertEqual(t.devices[0].chains[2].name, "Snare Drum")

    def test_split_pads_with_layers(self):
        t = self.song.tracks[7]; t.devices.insert(0, fake_live.device("909 Core Kit")); rack = t.devices[0]
        rack.layer(36, "Kick Sub"); rack.drum_pads[47].chains.append(rack.drum_pads[46].chains[0])  # two sounds on one pad, one sound on two pads
        done = self.ok({"op": "split_pads", "tracks": ["7"]})["done"][0]; new = self.song.tracks[8:14]
        self.assertIn("6 Audiospuren", done); self.assertNotIn("stumm", done)
        self.assertEqual([x.name for x in new], ["Kick 909", "Kick Sub", "Snare 909", "Clap 909", "Closed Hat", "Open Hat"])
        self.assertEqual(len({x.input_routing_channel.display_name for x in new}), 6); self.assertEqual(rack.chains[-1].name, "Kick Sub")

    def test_split_one_pad_with_layers(self):
        t = self.song.tracks[7]; t.devices.insert(0, fake_live.device("909 Core Kit")); t.devices[0].layer(38, "Snare Noise")
        done = self.ok({"op": "split_pads", "tracks": ["7"], "chain": "Snare 909"})["done"][0]
        self.assertEqual([x.name for x in self.song.tracks[8:10]], ["Snare 909", "Snare Noise"]); self.assertIn("Kick 909", done); self.assertNotIn("Noise", done.split("stumm")[-1])

    def test_split_some_pads(self):
        t = self.song.tracks[7]; t.devices.insert(0, fake_live.device("909 Core Kit"))
        done = self.ok({"op": "split_pads", "tracks": ["7"], "chain": "kick, Snare 909"})["done"][0]
        self.assertEqual([x.name for x in self.song.tracks[8:10]], ["Kick 909", "Snare 909"])
        self.assertIn("Clap 909", done); self.assertEqual([p.mute for p in t.devices[0].drum_pads if p.chains], [False] * 5); self.assertEqual(t.output_routing_type.display_name, "Sends Only")

    def test_split_outputs(self):
        t = self.song.tracks[7]; d = fake_live.device("Reverb"); d.name, d.outs = "Digi-Box II", ["Track %d" % i for i in range(1, 17)] + ["Input"]; t.devices = [d]
        r = self.ok({"op": "split_outputs", "tracks": ["7"], "name": "Digi"}); new = self.song.tracks[8:25]
        self.assertEqual(([x.name for x in new][0], [x.name for x in new][15:]), ("Track 1", ["Track 16", "Input"])); self.assertTrue(all(x.arm for x in new)); self.assertFalse(t.arm)
        self.assertEqual([x.input_routing_channel.display_name for x in new], [o + "-Digi-Box II" for o in d.outs])
        self.assertEqual({(x.input_routing_type.display_name, x.current_monitoring_state) for x in new}, {(t.name, 0)}); self.assertEqual(t.output_routing_type.display_name, "Main")
        self.assertEqual((r["group"]["name"], r["group"]["ids"], r["group"]["rows"]), ("Digi", [str(i) for i in range(7, 25)], list(range(7, 25)))); self.assertEqual(r["group"]["titles"][7], t.name)

    def test_split_some_outputs(self):
        t = self.song.tracks[7]; d = fake_live.device("Reverb"); d.name, d.outs = "Digi", ["Track 1", "Track 2", "Input"]; t.devices, n = [d], len(self.song.tracks)
        self.assertIn("Track 2", self.run_({"op": "split_outputs", "tracks": ["7"], "chain": "Track 9"})["error"]); self.assertEqual(len(self.song.tracks), n)
        self.assertNotIn("group", self.ok({"op": "split_outputs", "tracks": ["7"], "chain": "input, Track 1", "on": False})); self.assertEqual([x.name for x in self.song.tracks[8:]], ["Input", "Track 1"])

    def test_no_outputs(self):
        n = len(self.song.tracks); self.assertIn("keine einzelnen", self.run_({"op": "split_outputs", "tracks": ["4"]})["error"]); self.assertEqual(len(self.song.tracks), n)

    def test_group_tracks(self):
        g = self.song.tracks[0]; g.fold_state = 1
        r = self.ok({"op": "group_tracks", "tracks": ["1", "2"], "name": "Kick & Snare"})["group"]; self.assertEqual((r["rows"], r["ids"], g.fold_state), ([1, 2], ["1", "2"], 0))
        self.assertIn("verschiedenen", self.run_({"op": "group_tracks", "tracks": ["1", "4"]})["error"]); self.assertIn("Returns", self.run_({"op": "group_tracks", "tracks": ["R0"]})["error"])
        self.assertNotIn("group", self.ok({"op": "mute", "tracks": ["1"]}))

    def test_view(self):
        v = self.e._app.view; look = lambda **a: self.ok(dict(a, op="view")).get("window")
        look(name="arrangement"); self.assertEqual(self.e.handle({"cmd": "state"})["view"], "Arranger")
        look(name="zoom", value="out"); self.assertEqual(v.zooms, [(2, False)] * 4)
        w = look(name="track_width", value="fit")[0]; self.assertEqual((w["what"], w["value"], len(w["rows"]), v.focused_document_view), ("width", "fit", len(self.song.tracks), "Session"))
        self.assertEqual(look(name="track_width", tracks=["4", "R0"])[0]["rows"], [4])
        self.assertEqual([x["what"] for x in look(name="fit", value="all")], ["fit_song", "fit_tracks"])
        look(name="groups"); self.assertEqual(self.song.tracks[0].fold_state, 1); self.assertEqual(len(look(name="track_width")[0]["titles"]), len(self.song.tracks) - 3)
        self.assertEqual(look(name="large")[0]["what"], "side"); self.assertNotIn("Browser", v.shown)
        self.assertEqual(look(name="sends", on=False)[0]["on"], False); self.assertIn("nicht", self.run_({"op": "view", "name": "x"})["error"])

    def test_scenes(self):
        self.ok({"op": "fire_scene", "scene": "Strophe"}); self.assertTrue(self.song.scenes[1].fired)
        self.ok({"op": "create_scene", "name": "Drop", "scene": 2}); self.assertEqual(self.song.scenes[2].name, "Drop")
        self.assertEqual(self.run_({"op": "delete_scene", "name": "Drop"})["error"], self.run_({"op": "delete_scene", "scene": "Drop"})["error"])
        r = self.run_({"op": "delete_scene", "scene": "Drop"}); self.assertTrue(r["needs_confirmation"]); self.assertEqual(len(self.song.scenes), 5)
        self.ok({"op": "delete_scene", "scene": "Drop"}, confirmed=r["error"]); self.assertEqual(len(self.song.scenes), 4)
        self.ok({"op": "record_clip", "tracks": ["4"], "bars": 4}); self.assertEqual(self.song.tracks[4].clip_slots[0].recorded, 16)
        self.assertIn("scharfen", self.run_({"op": "fire_scene", "scene": 1})["error"])
        self.ok({"op": "signature", "value": "6/8"}, {"op": "scale", "name": "F# moll"}); self.assertEqual((self.song.signature_numerator, self.song.root_note, self.song.scale_name), (6, 6, "Minor"))
        self.assertFalse(self.run_({"op": "signature", "value": "3/5"})["ok"])

    def test_track_by_name(self):
        self.ok({"op": "mute", "tracks": ["Bass"]}); self.assertTrue(self.song.tracks[4].mute)
        self.assertFalse(self.run_({"op": "mute", "tracks": ["Ba"]})["ok"])

    def test_hear(self):
        s = self.song; s.loop = True; s.tracks[1].solo = True
        import music; clock = iter(range(0, 100000)); old = music.time.time; music.time.time = lambda: next(clock) * .5  # half a second per look
        seen = []
        try:
            r = self.e.handle({"cmd": "run", "actions": [{"op": "hear", "tracks": ["4"], "bar": 1, "bars": 4}]})
            while not isinstance(r, dict):
                try: next(r)
                except StopIteration as stop: r = stop.value
                s.tick(); seen.append((s.is_playing, s.loop, s.tracks[1].solo, s.tracks[4].solo))
        finally: music.time.time = old
        self.assertTrue(r["ok"], r); self.assertIn("Bass ab Takt 1", r["done"][0]); self.assertIn((True, False, False, True), seen)
        self.assertEqual((s.is_playing, s.loop, s.tracks[1].solo, s.tracks[4].solo), (False, True, True, False))
        self.assertFalse(self.run_({"op": "hear", "bar": 900})["ok"])
        s.record_mode = True; self.assertFalse(self.run_({"op": "hear"})["ok"])

    def test_levels(self):
        self.song.master_track.output_meter_left = .96
        t = self.ok({"op": "levels", "bars": .25})["done"][0]
        self.assertIn("Main: Spitze +3,0 dB – übersteuert", t); self.assertIn("-5,3 dB", t); self.assertFalse(self.song.is_playing)
        self.song.record_mode = True; self.assertFalse(self.run_({"op": "levels"})["ok"])

    def test_volume(self):
        self.ok({"op": "volume", "tracks": ["1", "2"], "db": -6})
        v = self.song.tracks[1].mixer_device.volume
        self.assertEqual(v.str_for_value(v.value), "-6.0 dB")
        self.ok({"op": "volume", "tracks": ["1"], "change_db": -2})
        self.assertEqual(v.str_for_value(v.value), "-8.0 dB")
        self.assertFalse(self.run_({"op": "volume", "tracks": ["1"], "db": 12})["ok"])
        self.assertEqual(v.str_for_value(v.value), "-8.0 dB")

    def test_params(self):
        self.ok({"op": "param", "tracks": ["1"], "device": "EQ Eight", "param": "1 Frequency A", "value": "1.5 kHz"},
                {"op": "param", "tracks": ["1"], "device": "eq eight", "param": "1 Filter Type A", "value": "Bell"},
                {"op": "param", "tracks": ["2"], "device": "Compressor", "param": "Ratio", "value": "4:1"},
                {"op": "param", "tracks": ["2"], "device": "Compressor", "param": "Attack", "value": "10 ms"})
        p = self.song.tracks[1].devices[0].parameters
        p = {x.name: x for x in p}
        self.assertEqual((p["1 Frequency A"].str_for_value(p["1 Frequency A"].value), p["1 Filter Type A"].value), ("1.50 kHz", 2))
        c = self.song.tracks[2].devices[0].parameters
        self.assertEqual((c[2].str_for_value(c[2].value), c[3].str_for_value(c[3].value)), ("4.00 : 1", "10.00 ms"))

    def test_create_then_use(self):
        self.ok({"op": "create_track", "kind": "audio", "name": "BGV 1", "color": "purple"},
                {"op": "insert_device", "tracks": ["N0"], "device": "Pro-Q 4"},
                {"op": "send", "tracks": ["N0"], "send": "reverb", "db": -10})
        t = self.song.tracks[-1]
        self.assertEqual((t.name, t.devices[0].name, t.mixer_device.sends[0].str_for_value(t.mixer_device.sends[0].value)), ("BGV 1", "Pro-Q 4", "-10.0 dB"))
        self.assertEqual(self.song.steps, 1)

    def test_delete_needs_confirmation(self):
        r = self.run_({"op": "mute", "tracks": ["1"]}, {"op": "delete_track", "tracks": ["1", "2"]})
        self.assertTrue(r["needs_confirmation"]); self.assertFalse(self.song.tracks[1].mute)
        self.ok({"op": "delete_track", "tracks": ["1", "2"]}, confirmed=r["error"])
        self.assertEqual([t.name for t in self.song.tracks[:2]], ["DRUMS", "Hi-Hats"])

    def test_stale_and_partial(self):
        fp = self.e.fingerprint(); self.song.tracks[1].name = "Kick 2"
        self.assertFalse(self.run_({"op": "mute", "tracks": ["1"]}, fingerprint=fp)["ok"])
        r = self.run_({"op": "mute", "tracks": ["1"]}, {"op": "insert_device", "tracks": ["1"], "device": "gibtsnicht"})
        self.assertEqual((r["ok"], r["failed_index"]), (False, 1))

    def test_clips_transport_undo(self):
        self.ok({"op": "quantize", "grid": "1/16", "number": 80}, {"op": "transpose", "number": -12}, {"op": "clip_gain", "tracks": ["5"], "db": -3},
                {"op": "loop", "bar": 9, "bars": 8}, {"op": "goto", "bar": 17}, {"op": "tempo", "number": 126}, {"op": "route", "tracks": ["7"], "name": "Sends Only"})
        c = self.song.view.detail_clip
        self.assertEqual((c.q, c.notes[0].pitch), ((5, .8), 48))
        self.assertEqual(self.song.tracks[5].arrangement_clips[0].gain_display_string, "-3.0 dB")
        self.assertEqual((self.song.loop_start, self.song.loop_length, self.song.current_song_time, self.song.tempo), (32, 32, 64, 126))
        self.ok({"op": "undo"}); self.assertEqual(self.song.undos, 1)

    def test_state(self):
        s = self.e.handle({"cmd": "state", "params_for": ["1"]}); json.dumps(s)
        self.assertEqual((s["selected_track"], s["tracks"][1]["group"]), ("5", "0")); self.assertIn("params", s["tracks"][1])

    def test_move_and_copy(self):
        self.ok({"op": "move_clip", "tracks": ["5"], "to_bar": 9})
        self.assertEqual(self.spans(5), [("Lead Vocal clip", 32, 48)])
        self.ok({"op": "duplicate_clip", "tracks": ["5"], "count": 2})
        self.assertEqual([x[1] for x in self.spans(5)], [32, 48, 64])
        self.ok({"op": "duplicate_clip", "tracks": ["5"], "at_bar": 9, "to_bar": 33, "to_track": "6"})
        self.assertEqual(self.spans(6)[1], ("Lead Vocal clip", 128, 144))
        self.assertIn("andere Spurart", self.run_({"op": "move_clip", "tracks": ["5"], "at_bar": 9, "to_track": "4"})["error"])

    def test_small_nudge_keeps_whole_clip(self):
        self.ok({"op": "move_clip", "tracks": ["5"], "to_bar": 3})
        self.ok({"op": "move_clip", "tracks": ["5"], "by_ms": -10})
        (_, s, e), = self.spans(5)
        self.assertAlmostEqual(s, 8 - .01 / 60 * 124); self.assertAlmostEqual(e - s, 16)

    def test_neighbours_move_together(self):
        self.ok({"op": "duplicate_clip", "tracks": ["5"], "count": 2})
        for by in (1, 5, -2):
            before = self.spans(5); self.ok({"op": "move_clip", "tracks": ["5"], "by_bars": by})
            self.assertEqual(self.spans(5), [(n, s + 4 * by, e + 4 * by) for n, s, e in before])

    def test_never_overwrites_silently(self):
        self.ok({"op": "duplicate_clip", "tracks": ["5"], "to_bar": 9}); before = self.spans(5)
        r = self.run_({"op": "move_clip", "tracks": ["5"], "at_bar": 1, "to_bar": 10})
        self.assertIn("liegt dort schon", r["error"]); self.assertEqual(self.spans(5), before)
        self.ok({"op": "move_clip", "tracks": ["5"], "at_bar": 1, "to_bar": 9, "overwrite": True})
        self.assertEqual(self.spans(5), [("Lead Vocal clip", 32, 48)])
        self.assertIn("vor dem Songanfang", self.run_({"op": "move_clip", "tracks": ["5"], "by_bars": -20})["error"])

    def test_delete_clip_asks_and_checks_again(self):
        r = self.run_({"op": "delete_clip"})
        self.assertIn("Bass clip", r["error"]); self.assertEqual(len(self.spans(4)), 1)
        self.song.view.detail_clip = self.song.tracks[5].arrangement_clips[0]
        self.assertFalse(self.run_({"op": "delete_clip"}, confirmed=r["error"])["ok"])
        self.assertEqual((len(self.spans(4)), len(self.spans(5))), (1, 1))
        r = self.run_({"op": "delete_clip"}); self.ok({"op": "delete_clip"}, confirmed=r["error"]); self.assertEqual(self.spans(5), [])

    def test_clip_settings_and_groups(self):
        self.ok({"op": "clip_off", "tracks": ["0"]}, {"op": "warp", "tracks": ["5"], "mode": "complex_pro"}, {"op": "clip_loop", "bars": 2}, {"op": "double_loop"},
                {"op": "groove", "tracks": ["1"], "name": "mpc"}, {"op": "clip_rename", "tracks": ["5"], "name": "Strophe 1"}, {"op": "create_clip", "tracks": ["7"], "at_bar": 9, "bars": 8})
        T = self.song.tracks
        self.assertEqual([t.arrangement_clips[0].muted for t in T[1:5]], [True, True, True, False])
        self.assertEqual((T[5].arrangement_clips[0].warp_mode, T[5].arrangement_clips[0].name, T[4].arrangement_clips[0].loop_end, T[1].arrangement_clips[0].groove.name), (6, "Strophe 1", 8, "MPC 16 Swing 57"))
        self.assertEqual(self.spans(7)[1][1:], (32, 64))

    def test_markers(self):
        self.song._pos = 20.0
        self.ok({"op": "set_marker", "name": "Refrain", "bar": 33}, {"op": "set_marker", "name": "Strophe", "bar": 9}, {"op": "set_marker", "name": "Hier"})
        self.assertEqual([(c.name, c.time) for c in self.song.cue_points], [("Refrain", 128), ("Strophe", 32), ("Hier", 20)]); self.assertEqual(self.song._pos, 20)
        self.ok({"op": "set_marker", "name": "Vers", "bar": 9}, {"op": "rename_marker", "name": "Refrain", "to_name": "Hook"}, {"op": "delete_marker", "name": "Hier"})
        self.assertEqual([c.name for c in self.song.cue_points], ["Hook", "Vers"])
        self.ok({"op": "next_marker"}); self.assertEqual(self.song._pos, 32)
        self.song.is_playing = True
        self.assertIn("gestoppt", self.run_({"op": "set_marker", "bar": 50})["error"]); self.assertEqual(len(self.song.cue_points), 2)

    def parts(self, i): return [(c.start_time, c.end_time, c.offset) for c in self.song.tracks[i].arrangement_clips]

    def test_split(self):
        self.ok({"op": "duplicate_clip", "tracks": ["5"]})
        self.ok({"op": "split_clip", "tracks": ["5"], "bar": 2.5})
        self.assertEqual(self.parts(5), [(0, 6, 0), (6, 16, 6), (16, 32, 0)])
        self.ok({"op": "split_clip", "tracks": ["5"], "at_bar": 5, "every_beats": 4})
        self.assertEqual(self.parts(5)[2:], [(16, 20, 0), (20, 24, 4), (24, 28, 8), (28, 32, 12)])
        self.assertIn("nichts zu schneiden", self.run_({"op": "split_clip", "bar": 50})["error"])

    def test_clear_range(self):
        r = self.run_({"op": "clear_range", "tracks": ["0", "5"], "bar": 2, "bars": 2})
        self.assertIn("Takt 2 bis Ende Takt 3 aus 4 Clips", r["error"]); self.assertEqual(self.parts(1), [(0, 16, 0)])
        self.ok({"op": "clear_range", "tracks": ["0", "5"], "bar": 2, "bars": 2}, confirmed=r["error"])
        for i in (1, 2, 3, 5): self.assertEqual(self.parts(i), [(0, 4, 0), (12, 16, 12)])
        r = self.run_({"op": "clear_range", "tracks": ["5"], "bar": 1, "bars": 1}); self.ok({"op": "clear_range", "tracks": ["5"], "bar": 1, "bars": 1}, confirmed=r["error"])
        self.assertEqual(self.parts(5), [(12, 16, 12)])

    def test_automation(self):
        s = self.song; v = s.tracks[4].mixer_device.volume; s.tracks[5].arm = True; s.loop = True
        self.ok({"op": "automate", "tracks": ["4"], "points": [{"bar": 2, "value": "0 dB"}, {"bar": 4, "value": "-12 dB"}]})
        self.assertAlmostEqual(number(v.str_for_value(v.auto[max(v.auto)])), -12, delta=.2)
        self.assertEqual((s.record_mode, s.session_automation_record, s.is_playing, s.tempo, s.loop, s.tracks[5].arm, s._pos), (False, False, False, 124.0, True, True, 0))
        eq = {"op": "automate", "tracks": ["5"], "target": "param", "device": "EQ Eight", "param": "1 Frequency A", "after": "back"}
        f = s.tracks[5].devices[0].parameters[3]; old = f.value
        self.ok(dict(eq, points=[{"bar": 3, "value": "200 Hz"}, {"bar": 5, "value": "8 kHz"}]))
        self.assertEqual(f.auto[max(f.auto)], old)
        s.is_playing = True; self.assertIn("gestoppt", self.run_(dict(eq, points=[{"bar": 3, "value": "200 Hz"}, {"bar": 5, "value": "8 kHz"}]))["error"])

    def test_sidechain(self):
        kick = fake_live.Obj(display_name="Kick"); sc = fake_live.Param("S/C On", 0, 0, 1, items=["Off", "On"])
        d = fake_live.Obj(name="Compressor", parameters=[sc], available_input_routing_types=[fake_live.Obj(display_name="No Input"), kick], input_routing_type=None)
        self.song.tracks[5].devices.append(d); self.ok({"op": "sidechain", "tracks": ["5"], "name": "kick"})
        self.assertIs(d.input_routing_type, kick); self.assertEqual(sc.value, 1)
        self.assertIn("nur von Hand", self.run_({"op": "sidechain", "tracks": ["5"], "device": "EQ Eight", "name": "kick"})["error"])

    def test_silent_eq_side(self):
        d = fake_live.Obj(name="EQ Eight X", global_mode=0, parameters=[fake_live.Param("On", 1, 0, 1), fake_live.Param("7 Gain B", 0, -12, 12, show=lambda v: "%.1f dB" % v)])
        self.song.tracks[5].devices.append(d); act = {"op": "param", "tracks": ["5"], "device": "EQ Eight X", "param": "7 Gain B", "value": "3 dB"}
        self.assertIn("nicht", self.run_(act)["error"]); self.assertEqual(d.parameters[1].value, 0)
        d.global_mode = 2; self.ok(act)

    def test_shy_plugin(self):
        d = fake_live.Obj(name="Valhalla", parameters=[fake_live.Param("Device On", 1, 0, 1, items=["Off", "On"]), fake_live.Shy("Decay", .3, show=lambda v: "%.2f s" % (.2 + 69.8 * v ** 3))])
        self.song.tracks[5].devices.append(d); p = d.parameters[1]
        self.ok({"op": "param", "tracks": ["5"], "device": "Valhalla", "param": "Decay", "value": "3 s"}); self.assertAlmostEqual(.2 + 69.8 * p.value ** 3, 3, delta=.02)
        was = p.value; self.assertIn("geht nur von", self.run_({"op": "param", "tracks": ["5"], "device": "Valhalla", "param": "Decay", "value": "500 s"})["error"]); self.assertEqual(p.value, was)

    def test_recording(self):
        self.assertIn("scharf", self.run_({"op": "record"})["error"]); self.assertFalse(self.song.record_mode)
        self.ok({"op": "arm", "tracks": ["5"]}, {"op": "channel", "tracks": ["5"], "name": "3/4"}, {"op": "monitor", "tracks": ["5"], "mode": "in"},
                {"op": "punch", "bar": 9, "bars": 4}, {"op": "record_quantize", "grid": "1/16"}, {"op": "overdub"}, {"op": "capture"}, {"op": "add_take_lane", "tracks": ["5"]})
        s, t = self.song, self.song.tracks[5]
        self.assertEqual((t.input_routing_channel.display_name, t.current_monitoring_state, len(t.take_lanes)), ("3/4", 0, 1))
        self.assertEqual((s.punch_in, s.punch_out, s.loop_start, s.loop_length, s.midi_recording_quantization, s.captured, s.record_mode), (True, True, 32, 16, 5, 1, False))
        self.ok({"op": "record", "bar": 5}); self.assertEqual((s.record_mode, s.is_playing), (True, True)); self.assertAlmostEqual(s._pos, 16, delta=.1)
        self.ok({"op": "channel", "tracks": ["6"], "name": "No Input"}); self.assertEqual(s.tracks[6].input_routing_type.display_name, "No Input")
        self.assertIn("Vorhanden", self.run_({"op": "channel", "tracks": ["6"], "name": "9"})["error"])


class English(unittest.TestCase):
    def test_every_text_has_english(self):
        """Every German text in the Live script goes through L() and has an entry with the same placeholders."""
        import ast, glob, re
        from english import TEXT
        holes = lambda s: re.findall(r"%\+?(?:\.\d)?[a-z%]", s)
        for de, en in TEXT.items(): self.assertEqual(holes(de), holes(en), de)
        for f in glob.glob(os.path.join(os.path.dirname(fake_live.__file__), "..", "ableton", "GroovePilot", "*.py")):
            if f.endswith("english.py"): continue
            with open(f) as h: tree = ast.parse(h.read())
            wrapped, docs = set(), set()
            for x in ast.walk(tree):
                if isinstance(x, ast.Call) and getattr(x.func, "id", "") == "L" and isinstance(x.args[0], ast.Constant):
                    wrapped.add(id(x.args[0])); self.assertIn(x.args[0].value, TEXT)
                if isinstance(x, ast.Expr): docs.add(id(x.value))
            for x in ast.walk(tree):
                if isinstance(x, ast.Constant) and isinstance(x.value, str) and id(x) not in wrapped | docs and not x.value.startswith("[^"):
                    self.assertIsNone(re.search(r"[äöüß„]|\b(nicht|kein|ist|und|auf|Takt|Spur)\b", x.value), "%s:%d %s" % (f, x.lineno, x.value))

    def test_answers(self):
        song, e = fake_live.make()
        def go(lang, *a):
            r = e.handle({"cmd": "run", "actions": list(a), "lang": lang})
            while not isinstance(r, dict):
                try: next(r)
                except StopIteration as stop: r = stop.value
                song.tick()
            return r
        self.assertEqual(go("en", {"op": "tempo", "number": 128}, {"op": "metronome", "on": True})["done"], ["Tempo 128 BPM", "Metronome on"])
        r = go("en", {"op": "delete_track", "tracks": ["4"]}); self.assertEqual(r["error"], "Really delete track Bass?")
        self.assertIn("There is no track", go("en", {"op": "mute", "tracks": ["99"]})["error"])
        self.assertIn("gibt es nicht", go("de", {"op": "mute", "tracks": ["99"]})["error"])


class BridgeTest(unittest.TestCase):
    def test_token(self):
        path = os.path.join(tempfile.mkdtemp(), "b.json")
        b = Bridge(lambda r: {"ok": True}, print, path)
        self.assertEqual(os.stat(path).st_mode & 0o777, 0o600)
        tok = json.load(open(path))["token"]
        for t, want in ((tok, b'{"ok": true}\n'), ("falsch", b"")):
            c = socket.create_connection(("127.0.0.1", b.port)); c.sendall(json.dumps({"token": t}).encode() + b"\n")
            for _ in range(5): b.poll()
            c.settimeout(1); self.assertEqual(c.recv(100), want); c.close()
        b.close(); self.assertFalse(os.path.exists(path))


class LongJob(unittest.TestCase):
    def test_others_wait(self):
        song, e = fake_live.make(); path = os.path.join(tempfile.mkdtemp(), "b.json"); b = Bridge(e.handle, print, path)
        with open(path) as f: tok = json.load(f)["token"]
        cs = [socket.create_connection(("127.0.0.1", b.port)) for _ in range(2)]
        for c, r in zip(cs, ({"cmd": "run", "actions": [{"op": "set_marker", "name": "A", "bar": 5}]}, {"cmd": "state"})): c.sendall(json.dumps(dict(r, token=tok)).encode() + b"\n")
        for _ in range(12): b.poll(); song.tick()
        out = []
        for c in cs: c.settimeout(1); out.append(json.loads(c.makefile().readline())); c.close()
        self.assertTrue(out[0]["ok"]); self.assertEqual(out[1]["locators"], [{"name": "A", "bar": 5}]); b.close()


unittest.main()
