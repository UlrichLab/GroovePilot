"""Larger simulated set, so sampled commands find the tracks they name."""
import os, sys, time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tests"))
import fake_live as f
from fake_live import Param, Track, Obj, hz, db
pct = lambda v: "%.0f %%" % (v * 100)
onoff = lambda n, v=0: Param(n, v, 0, 1, items=["Off", "On"])
ms = lambda v: "%.2f ms" % (.1 * 10000 ** v)
D = f.DEVICES
gen = lambda *p: (lambda: [onoff("Device On", 1)] + [x() for x in p] + [Param("Dry/Wet", 1., show=pct)])
P = lambda n, v, show, lo=0., hi=1.: (lambda: Param(n, v, lo, hi, show=show))
Q = lambda n, *i: (lambda: Param(n, 0, 0, len(i) - 1, items=list(i)))
G = lambda n, lo=-36, hi=36: P(n, 0, lambda v: "%.2f dB" % v, lo, hi)
D["Compressor"] = gen(P("Threshold", .8, db), P("Ratio", .3, lambda v: "%.2f : 1" % (1 + 19 * v)), P("Attack", .3, ms), P("Release", .5, ms), Q("Auto Release On/Off", "Off", "On"),
                      G("Output Gain"), Q("Makeup", "Off", "On"), Q("Model", "Peak", "RMS", "Expand"), P("Knee", .3, lambda v: "%.1f dB" % (18 * v)), Q("S/C On", "Off", "On"))
D["Glue Compressor"] = gen(P("Threshold", .8, db), G("Makeup", 0, 20), Q("Attack", "0.01", "0.1", "0.3", "1", "3", "10", "30"), Q("Ratio", "2", "4", "10"), Q("Peak Clip In", "Off", "On"))
D["Utility"] = gen(Q("Left Inv", "Off", "On"), Q("Right Inv", "Off", "On"), Q("Channel Mode", "Left", "Both", "Right", "Swap"), P("Stereo Width", 1, pct, 0, 4), Q("Mono", "Off", "On"), Q("Bass Mono", "Off", "On"), P("Bass Freq", .4, hz), G("Gain"), Q("Mute", "Off", "On"))
D["Reverb"] = gen(P("Predelay", .2, ms), P("Decay Time", .3, lambda v: "%.2f s" % (.2 + 20 * v)), P("Room Size", .4, lambda v: "%.2f" % (500 * v)), P("ER Level", .5, db), P("Diffusion", .6, pct), P("Stereo Image", .8, lambda v: "%.1f" % (120 * v)), Q("Freeze On", "Off", "On"))
D["Echo"] = D["Delay"] = gen(P("Feedback", .5, pct), Q("L 16th", "1", "2", "3", "4", "5", "6", "8", "16"), Q("R 16th", "1", "2", "3", "4", "5", "6", "8", "16"), Q("Ping Pong", "Off", "On"), P("LP Freq", .8, hz), P("HP Freq", .1, hz), Q("Duck On", "Off", "On"))
D["Saturator"] = gen(G("Drive"), Q("Type", "Analog Clip", "Soft Sine", "Medium Curve", "Hard Curve"), G("Output", -36, 0), Q("Soft Clip", "Off", "On"), Q("DC", "Off", "On"))
D["Limiter"] = gen(G("Gain", -24, 24), G("Ceiling", -24, 0), P("Release time", .5, ms))
D["Gate"] = gen(P("Threshold", .5, db), G("Return", 0, 24), P("Attack", .1, ms), P("Hold", .4, ms), P("Release", .5, ms))
D["Drift"] = D["Wavetable"] = gen(P("Filter Freq", .6, hz), P("Filter Res", .2, pct), P("Amp Attack", .1, ms), P("Amp Decay", .5, ms), P("Amp Release", .5, ms), P("LFO Rate", .4, lambda v: "%.2f Hz" % (30 * v)), P("Noise Gain", .1, db), Q("Osc 2 Oct", "-1", "0", "1", "2"))
D["Drum Buss"] = gen(P("Drive", .1, pct), P("Crunch", 0, pct), P("Boom Amount", 0, pct), P("Boom Frequency", .3, hz), P("Transients", 0, lambda v: "%.2f" % v, -1, 1))
D["Multiband Dynamics"] = gen(P("Low-Mid Crossover", .3, hz), G("Output Gain (Low)", -24, 24), G("Output Gain (Mid)", -24, 24), G("Output Gain (High)", -24, 24))
D["Auto Filter"] = gen(P("Frequency", .7, hz), P("Resonance", .1, pct), Q("Filter Type", "Low-pass", "High-pass", "Band-pass"))
D["Auto Pan"] = gen(P("Amount", .5, pct), Q("Sync Rate", "1/2", "1/4", "1/8", "1/16"))
for n in "Operator,Analog,Electric,Tension,Collision,Meld,Sampler,Impulse,Amp,Cabinet,Tuner,Corpus,Grain Delay,Beat Repeat,Vocoder,Shifter,Spectral Time,Spectral Resonator,Hybrid Reverb,Roar,Redux,Erosion,Vinyl Distortion,Resonators,EQ Three,Channel EQ,Chorus-Ensemble,Phaser-Flanger,Filter Delay,Overdrive,Pedal,Dynamic Tube,Looper,Spectrum,Auto Shift".split(","):
    D.setdefault(n, gen(P("Amount", .5, pct)))

def make():
    song, e = f.make(); T = song.tracks; g = T[0]
    T[1:] = [Track(song, "Kick", group=g, devices=["EQ Eight", "Compressor", "Saturator"]), Track(song, "Snare", group=g, devices=["EQ Eight", "Compressor", "Gate"]), Track(song, "Hi-Hats", group=g, devices=["EQ Eight"]),
             Track(song, "Toms", group=g, devices=["Gate"]), Track(song, "Overheads", group=g, devices=["Utility"]), Track(song, "Percussion", group=g)]
    for n, k, d in [("Bass", "midi", ["Drift", "EQ Eight", "Compressor", "Utility", "Saturator"]), ("Gitarre L", "audio", ["EQ Eight"]), ("Gitarre R", "audio", ["EQ Eight"]), ("Piano", "midi", ["EQ Eight"]), ("Synth Lead", "midi", ["Wavetable", "Utility"]), ("Pad", "midi", ["Drift", "Auto Pan", "Auto Filter"]),
                    ("Lead Vocal", "audio", ["EQ Eight", "Compressor", "Drum Buss"]), ("Backing Vocals 1", "audio", ["EQ Eight"]), ("Backing Vocals 2", "audio", ["EQ Eight"]), ("Scratch Vocals", "audio", []), ("Drum-Bus", "audio", ["Glue Compressor", "Drum Buss", "EQ Eight"]), ("Referenztrack", "audio", []), ("Audio 1", "audio", [])]:
        T.append(Track(song, n, k, devices=d))
    song.return_tracks = [Track(song, "A-Hall", "return", devices=["Reverb", "EQ Eight"]), Track(song, "B-Delay", "return", devices=["Echo"])]
    song.master_track = Track(song, "Main", "main", devices=["EQ Eight", "Glue Compressor", "Multiband Dynamics", "Utility", "Limiter"])
    for t in T:
        t.mixer_device.sends[0].value = .5; t.mixer_device.sends[1].value = .4
        t.available_output_routing_types = [Obj(display_name=n) for n in ["Main", "Sends Only", "Ext. Out"] + [x.name for x in T if x is not t]]
        t.available_input_routing_types = [Obj(display_name=n) for n in ["All Ins", "Ext. In", "Resampling", "No Input"] + [x.name for x in T if x is not t]]
        if t._clips:
            audio = t.arrangement_clips[0].is_audio_clip
            t.arrangement_clips = [f.Clip("%s %s" % (t.name, n), audio, b * 4, l * 4) for n, b, l in (("Intro", 0, 8), ("Strophe", 8, 16), ("Refrain", 32, 16))]
    for n, b in ("Intro", 0), ("Strophe", 8), ("Refrain", 32), ("Drop", 48), ("Bridge", 64): song.cue(n, b * 4.0)
    song.view.selected_track = next(t for t in T if t.name == "Lead Vocal"); song.view.detail_clip = song.view.selected_track.arrangement_clips[0]
    T.append(Track(song, "Drumkit", "midi")); T[-1].devices.append(f.device("909 Core Kit")); T[-1].arrangement_clips = []
    T.append(Track(song, "Akkorde", "midi", devices=["Drift"])); T[-1].arrangement_clips = []
    for i, n in enumerate(("Idee A", "Idee B")): sl = T[7].clip_slots[i]; sl.create_clip(16); sl.clip.name = n
    for t in T: t.available_output_routing_types += [Obj(display_name=n) for n in ("Drumkit", "Akkorde") if n != t.name]
    for n in ("CLA-76", "CLA-2A", "Ozone 11", "Pro-L 2", "Pro-DS", "Auto-Tune Pro", "Melodyne", "Kontakt 8", "J37 Tape", "Digitakt II", "Digitone", "Youlean Loudness Meter 2"): e._plugins[n] = Obj(name=n)
    return song, e

if __name__ == "__main__":
    from bridge import Bridge
    song, e = make(); b = Bridge(e.handle, print, sys.argv[1])
    while True: song.tick(); b.poll(); time.sleep(.01)
