# Working on GroovePilot

Handover for anyone, person or coding agent, who continues this project. `README.md` explains what the app does and how to
use it; this file explains how it is built, which decisions stand, and what is open. Keep it up to date.

## The idea

Control Ableton Live by voice or text, in German and English: a small Mac app plus a control surface in Live. It should do the
work itself (load and set any plug-in, edit clips, write automation and MIDI, judge the sound) and know Live without needing the manual.
The owner writes German, often dictated, so expect misheard words ("Crew Pilot" = GroovePilot, "Trains" = chains). Answer in German.

## Standing decisions

- **The repository is public.** No names of AI products or their makers in code, texts, commits or release notes, and no
  co-author or "generated with" lines. No real names, mail addresses, user names or paths of a Mac, no keys.
- Commit as `GroovePilot <230053256+UlrichLab@users.noreply.github.com>`.
- Push, open pull requests and publish releases only when the owner asks for it.
- The AI program is set up outside the repository, in `~/Library/Application Support/GroovePilot/assistant.json`.
- Never change, restart or reinstall the owner's Live or PlugShelf while they work in it. Ask first. Try out loading racks only
  in an empty set they opened for it, on a scratch track.
- Advice never changes a set by itself; deleting always asks first. Actions report what Live really shows afterwards, not what was wished for.
- Single plug-ins are loaded by GroovePilot directly. PlugShelf is for chains, analysis and frequency knowledge.
- GroovePilot uses PlugShelf's analyzer and does not get one of its own.

## How it fits together

```
sentence ─ Parser (instant, offline) ─┐
        └─ Brain (AI program, JSON) ──┴─ Assistant ─ Bridge ─ TCP, JSON lines ─ control surface in Live
                                            ├─ Ears / Chains ─ HTTP 127.0.0.1:47900 ─ PlugShelf
                                            └─ Knowledge (built-in articles)
```

| File | What it does |
| --- | --- |
| `app/Sources/GroovePilotCore/Assistant.swift` | The way from sentence to answer: look-ups, second AI call, confirmation, chain lists, listening |
| `…/Brain.swift` | Prompt, JSON schema and the list of allowed operations, call of the AI program |
| `…/Parser.swift` | Clear commands without AI |
| `…/Bridge.swift` | Connection to Live; port and key are in `~/Library/Application Support/GroovePilot/bridge.json` |
| `…/Ears.swift` | Listening through PlugShelf, its Live Analyzer and Freq Charts |
| `…/Chains.swift` | Finds, explains and builds PlugShelf's chains; its knowledge of frequencies and instruments |
| `app/Sources/GroovePilot/` | Window, talk key, speech |
| `ableton/GroovePilot/ops.py`, `arrange.py`, `cut.py`, `music.py` | Operations in Live, each a method `op_<name>` |
| `ableton/GroovePilot/bridge.py`, `surface.py` | Server inside Live |
| `knowledge/themen.json`, `regler.json` | Articles about Live and explanations of its controls (German) |

**A new operation** needs: `op_<name>` in Python, its name and a paragraph in `Brain.swift` (new fields in the schema too),
English texts in `english.py`, a test in `tests/test_ableton.py`, and a sentence in `tests/*.txt`.

**Languages:** German is the source. Swift: `L("deutsch", "english")`. Python: `L("deutsch")`, looked up in `english.py`; a test
fails when an English text is missing.

### PlugShelf

A separate app by the same owner ([repository](https://github.com/UlrichLab/PlugShelf)) with a local server; POST needs the header `X-PlugShelf: 1`.

- **Chains** live in the JavaScript of its web page. `Chains.swift` loads that code from the running app into JavaScriptCore with
  a dummy page. Only GET, `/api/rack/plan` and `/api/rack/build` get through; everything else is swallowed so that PlugShelf's
  settings stay untouched. The rack is written into the User Library, then the control surface loads it on the track
  (`op_load_rack`). PlugShelf's own Live script is not needed. The first search takes a few seconds, later ones are fast.
- **Listening** uses `/api/listen` while Live plays. For one track it is played alone.
- **Analyzer and Freq Charts** need a PlugShelf newer than 0.14.0; older versions simply show nothing:
  - `POST /api/analyzer` with `{"alone": "Bass"}` shows one track, `""` the master, `null` everything as before; also `front`,
    `clear`, and `{"values": "Bass"}` for the measured values. Answer: `found` (false: PlugShelf has no ear on that track), `values`.
  - `POST /api/freq` with `{"name", "what", "now": 120 levels, "moves": [{"kind", "hz", "gain", "q"}]}` draws the measured curve
    and, dashed over it, what the suggested EQ would make of it. `now` runs from 20 Hz, twelve levels per octave.

## Building and testing

macOS 14 or newer with the Swift tools and Python 3. No packages to install, no secrets needed.

```bash
python3 tests/test_ableton.py          # simulated Live, 2 seconds
swift test --package-path app          # app logic; two PlugShelf tests are skipped without it
./build.sh                             # GroovePilot.app
```

These three work on any Mac, also in the cloud. The rest needs the owner's Mac:

| Needs | Test |
| --- | --- |
| The AI program | `tests/saetze.sh NEW_FOLDER [FILE]`: whole sentences against a simulated Live. Files: `saetze`, `musik`, `fragen` (German), `sentences` (with `GROOVEPILOT_LANG=en`) |
| AI program and PlugShelf | `python3 tests/shelf_probe.py 47966 &`, then `PLUGSHELF_URL=http://127.0.0.1:47966 tests/saetze.sh NEW_FOLDER tests/chains.txt` (`chains_en.txt` in English). The probe only pretends to build racks |
| PlugShelf | `SHELF_PROBE=1 swift test --package-path app` |
| Live | `python3 tests/live.py '{"cmd": "state"}'` |

Without the AI program, `GroovePilot --ask "Mute the bass"` still answers simple commands against `tests/testset.py`
(environment: `GROOVEPILOT_INFO`, `GROOVEPILOT_LANG`, `GROOVEPILOT_ASSISTANT`, `PLUGSHELF_URL`).

AI answers vary: a sentence that fails once is worth a second run, but look for a cause in the code first.
After changing Python files run `./install.sh`; `python3 tests/live.py '{"cmd": "reload"}'` loads them without restarting Live.
Release: raise the version in `build.sh`, run `./release.sh` (it stops when it finds traces of the Mac), then create the release.

## State on 27 December 2026

Version 0.1 is released. Since then, not released yet: chains, frequency knowledge, analyzer and Freq Charts. All tests above pass.

Open:

1. The two additions to PlugShelf (`/api/analyzer` with `alone` and `values`, `/api/freq`) are written and tested in a copy, but not yet
   part of PlugShelf. The owner decides.
2. Not tried in a real Live yet: loading a chain, and the single track in the analyzer while listening.
3. Then: new version and release.

Limits set by Live's interface (no saving or exporting, no freezing, no reading of existing automation …) are listed in the README.
