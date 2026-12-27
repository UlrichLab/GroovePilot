<p align="center"><img src="docs/icon.png" width="180" alt="GroovePilot icon: a smiley with a chef's hat above the word Live"></p>
<h1 align="center">GroovePilot</h1>
<p align="center"><b>Talk to Ableton Live. You make the creative decisions, GroovePilot does the clicking.</b><br>
macOS · Ableton Live 12 · English and German<br><br>
<a href="../../releases/latest"><b>Download</b></a></p>

GroovePilot is a small Mac app that floats above Ableton Live. Hold a key, say what you want, let go. It works on your real
set: tracks, clips, devices, plug-ins, automation, MIDI notes, scenes and racks. You can type instead of speaking, ask how
something in Live works, or ask for advice on your sound.

<p align="center">
  <img src="docs/conversation.webp" width="38%" alt="A conversation: turning the bass down and asking about a muddy bass">
  &nbsp;&nbsp;
  <img src="docs/start.webp" width="38%" alt="The start window in German with example sentences">
</p>

**Contents:** [What it can do](#what-it-can-do) · [Things to say](#things-to-say) · [Requirements](#requirements) ·
[Installation](#installation) · [The AI program](#the-ai-program) · [Using it](#using-it) · [Safety](#safety) ·
[Your data](#your-data) · [Limits](#limits) · [For developers](#for-developers)

## What it can do

| Area | What you can ask for |
| --- | --- |
| **Mixing** | Volume, pan, sends, mute, solo, arm, routing, colors, names |
| **Tracks** | Create audio, MIDI and return tracks, duplicate, delete, select, put tracks into a group |
| **Devices and plug-ins** | Insert Live's devices and installed VST/AU plug-ins, set any parameter Live shows, switch devices on and off, choose a sidechain source, an audio track for every output of a plug-in (Digitakt, Kontakt …), all in one group |
| **Clips** | Move, copy, cut, clear ranges, loop, warp, rename, transpose, quantize, clip gain, groove |
| **Automation** | Write volume, pan, send and parameter automation: fades, filter sweeps, throws |
| **MIDI** | Write chords, bass lines, melodies and drum patterns; change velocity, length, legato, humanize, fit to a scale |
| **Loop to song** | Splits a loop on several tracks into intro, build-up, drop, break and outro and writes the arrangement after you agree; the loop stays as it is |
| **Composing** | Whole songs and orchestral pieces on several tracks, or single parts, in 152 styles, 113 scales and every key; 170 chord progressions, 114 chord types, 15 voicings such as drop 2, rootless or upper structures; written by built-in rules without an AI |
| **Sounds** | Search your browser for presets, kits and samples, preview and load them, step to the next one |
| **Session View** | Launch, create, copy and edit scenes, record clips, copy a scene into the arrangement |
| **Racks** | Chains, macros and variations, single pads of a Drum Rack, an audio track for every drum sound, choke groups |
| **Recording** | Record, punch in and out, overdub, capture MIDI, monitoring, take lanes |
| **Views** | Switch between Session and Arrangement, make tracks narrower or wider, fit all tracks or the whole song on one screen, zoom, fold groups, show and hide browser, detail view and mixer sections |
| **Navigation** | Tempo, time signature, scale, loop, markers, metronome, undo and redo |
| **Levels** | Plays a few bars and tells you the peaks and what is clipping |
| **Listening** | Together with [PlugShelf](https://github.com/UlrichLab/PlugShelf): loudness in LUFS, true peak, tonal balance, stereo width and resonances, for the whole mix or a single track, with suggestions |
| **Chains** | Search PlugShelf's more than 800 effect and instrument chains by what they are for, and load them as a rack on the track you name |
| **Questions** | Built-in articles about Live, plus an explanation for the controls of Live's own devices |

## Things to say

| English | Deutsch |
| --- | --- |
| Turn the bass down 2 dB | Bass 2 dB leiser |
| Put a compressor on the vocals, ratio 4 to 1 | Setz einen Compressor auf die Vocals, Ratio 4 zu 1 |
| Copy the verse of the lead vocals to bar 81 | Kopier die Strophe der Lead Vocals auf Takt 81 |
| Fade out the bass from bar 45 to 49 | Blende den Bass von Takt 45 bis 49 aus |
| Write a four bar bassline in A minor on a new MIDI track | Schreib eine Bassline in A-Moll, vier Takte, auf eine neue MIDI-Spur |
| Write a liquid drum and bass song in F minor | Schreib einen Liquid-Drum-and-Bass-Song in F-Moll |
| Compose a symphony in C minor | Komponiere eine Sinfonie in C-Moll |
| Search for a warm pad sound | Such einen warmen Pad-Sound |
| Is anything clipping? | Übersteuert etwas? |
| Listen to the chorus and tell me what to improve | Hör dir den Refrain an und sag mir, was ich verbessern kann |
| Load a warm vocal chain on Lead Vocal | Lade eine warme Vocal-Chain auf Lead Vocal |
| Which chains are there for a techno kick? | Welche Chains gibt es für eine Techno-Kick? |
| How does sidechain work on the Compressor? | Wie funktioniert Sidechain beim Compressor? |

## Requirements

- macOS 14 or newer, Apple silicon or Intel
- Ableton Live 12 (developed and tested with Live 12.4 Suite)
- For free sentences, questions and advice: a command-line AI program, see [below](#the-ai-program).
  Simple commands work without it.
- Optional, for listening and chains: [PlugShelf](https://github.com/UlrichLab/PlugShelf) and macOS 14.2 or newer

## Installation

1. Download `GroovePilot-…-mac.zip` from the [latest release](../../releases/latest), unpack it and drag **GroovePilot.app**
   into your Applications folder.
2. Open the folder **For Live** from the download and copy the folder **GroovePilot** inside it to
   `Music/Ableton/User Library/Remote Scripts`. If `Remote Scripts` does not exist, create it.
3. Restart Live and open **Settings › Link, Tempo & MIDI**. In a free row choose **GroovePilot** as control surface and
   leave input and output on **None**.
4. Open GroovePilot. It is not notarized by Apple, so macOS blocks it the first time. Go to **System Settings › Privacy &
   Security**, scroll down and click **Open Anyway**. The dot at the top of the window turns green when Live is connected.
5. The first time you speak, macOS asks for the microphone and for speech recognition. Allow both.

**Updates:** GroovePilot looks for a new version when it starts and every six hours, shows what is new and asks before it installs. It checks the
download, replaces the app and the files for Live, and restarts itself. The previous version stays in
`~/Library/Application Support/GroovePilot/Previous version`. Under the gear you can check by hand or turn this off. Version 0.1 cannot do this
yet, so install the first newer version yourself.

You would rather build it yourself? See [For developers](#building-it-yourself).

## The AI program

Clear, simple commands such as “Mute the bass” are understood by GroovePilot itself, at once and offline. Everything else goes
to an AI program for the command line that you install and sign in to yourself. It may cost money, depending on your
provider. Tell GroovePilot where it is in `~/Library/Application Support/GroovePilot/assistant.json`:

```json
{
  "tool": "/path/to/the/program",
  "fast": "name of a quick model for commands",
  "thorough": "name of a stronger model for questions and advice"
}
```

`fast` and `thorough` may be left out. With `"name"` you choose what the switch in the window calls it. A second program goes under
`"second": {"name": "…", "tool": "/path/to/it"}`; it has to understand `exec`, `--ephemeral`, `--ignore-user-config`, `--sandbox read-only`,
`--disable` and `-c`, and to print the plain JSON answer. GroovePilot was written and tested for one particular program, so others need to
offer the same options: `-p`, `--model`, `--tools`, `--strict-mcp-config`, `--setting-sources`,
`--no-session-persistence`, `--output-format json`, `--system-prompt` and `--json-schema`. It reads the request from
standard input and expects the answer in the field `structured_output`. For another program, adapt
[`Brain.swift`](app/Sources/GroovePilotCore/Brain.swift).

**It needs the AI less and less.** A sentence the AI has understood once, such as “bring the snare back a little”, is remembered on your Mac and works
at once from then on, for other tracks too. Say “undo” right after a sentence and it is forgotten again. For everything else the AI only gets the
instructions and names that fit the request.

**Local instead of online (experimental):** with [Ollama](https://ollama.com) and a model installed, choose **Ollama** in the window. Then nothing
leaves your Mac. GroovePilot takes the largest model that needs at most a quarter of your memory. Local models understand less, and beside a
large set they can be slow.

## Using it

- **Speak:** hold <kbd>⌃</kbd><kbd>⌥</kbd><kbd>S</kbd>, talk, let go. A short tap keeps listening until the next tap. It
  works while Live is in front. Under the gear you can choose <kbd>⌃</kbd><kbd>⌥</kbd><kbd>Space</kbd> or <kbd>F6</kbd>.
- **Type:** write into the field at the bottom and press Return.
- **Language:** **DE** and **EN** at the top switch speech recognition, answers and the whole window.
- **Read aloud:** the gear has a switch that lets GroovePilot speak its answers.
- **Listening:** keep PlugShelf open. GroovePilot plays the part in Live while PlugShelf measures, so it takes as long as the
  part itself. Press stop in Live to end early. Solo, loop and position are put back afterwards.
- **Chains:** keep PlugShelf open. It picks the plug-ins you own for each chain and writes the rack; GroovePilot puts it on the
  track. A chain with its own instrument goes on an empty MIDI track.
- **Seeing it:** with a PlugShelf newer than 0.14.0, its Live Analyzer shows the track GroovePilot is listening to, and Freq
  Charts draws the measured curve with the suggested EQ over it.

## Safety

- Advice never changes anything by itself. GroovePilot shows its suggestion and waits for your **Yes**.
- Deleting tracks, clips, scenes and devices always asks first.
- Existing clips are not overwritten unless you say so.
- Recording only starts when you clearly ask for it.
- You can take changes back with undo. Automation is written by playing the part once in real time and may need two undo steps.
- The connection to Live only listens on your own Mac and is protected by a random key.

Still, save your set before you let any tool change it.

## Your data

- **Speech** is turned into text on your Mac. No audio is sent by GroovePilot.
- **Simple commands** are handled on your Mac.
- **Free sentences** go through the AI program you set up, usually to its provider's servers. What is sent: your sentence and
  the last few messages, names of tracks, clips, devices, plug-ins, scenes and pads, parameter values, for some requests MIDI
  notes, for listening the measured numbers, and matching built-in articles.
- **Updates:** GroovePilot asks GitHub for the newest version. Nothing about you or your set is sent.
- With the local AI all of this stays on your Mac.
- Learned sentences are in `~/Library/Application Support/GroovePilot/learned.json`. Delete the file to start afresh.
- PlugShelf passes on measurements only, no sound. Names, purposes and plug-ins of matching chains can be part of what is sent.

## Limits

- Live's interface for control surfaces does not allow everything. GroovePilot cannot save or export the set, freeze
  tracks, make real clip fades, or read and delete existing automation.
- Grouping, track width, fitting the arrangement and the sections of the mixer go through Live's own window. macOS asks once whether
  GroovePilot may do that: System Settings → Privacy & Security → Accessibility. Everything else works without it. After an update
  you may have to switch it off and on again. For the width, Live comes to the front and the pointer is borrowed for a moment.
- It only reaches plug-in parameters that the plug-in shows in Live. Some need **Configure** in Live first.
- The level check reads Live's peak meters, which end at +6 dB. For LUFS and true peak it needs PlugShelf.
- Suggestions come from an AI and from measurements. They are a starting point, your ears decide. A detected key is only an
  estimate.
- This is an early version, tested mostly with a simulated set and small real ones. The built-in articles are in German;
  answers in English are written from them.

## For developers

### Building it yourself

You need Apple's command line tools with Swift (`xcode-select --install`).

```bash
git clone https://github.com/UlrichLab/GroovePilot.git
cd GroovePilot
./build.sh      # builds GroovePilot.app
./install.sh    # copies the control surface into ~/Music/Ableton/User Library, then restart Live
```

After a new build macOS may ask for the microphone and speech recognition again. `./release.sh` builds the download for
Apple silicon and Intel; it needs Xcode.

### Source layout and tests

| Path | Purpose |
| --- | --- |
| `app/` | The Mac app in Swift: window, speech, instant commands (`Parser.swift`), learned sentences (`Habits.swift`), AI (`Brain.swift`, `Context.swift`, `LocalAI.swift`), PlugShelf (`Ears.swift` for listening, `Chains.swift` for chains and frequencies) |
| `ableton/GroovePilot/` | The control surface in Python that runs inside Live |
| `knowledge/` | Built-in articles about Live and its controls |
| `tests/` | Tests with a simulated Live, and whole sentences through the real app |
| `icon/` | Draws the app icon |
| `docs/` | Texts and pictures; `neues.json` holds what is new in each version, in both languages |

```bash
python3 tests/test_ableton.py                              # control surface against a simulated Live
swift test --package-path app                              # app logic
tests/saetze.sh NEW_FOLDER                                 # German sentences, needs the built app and the AI program
GROOVEPILOT_LANG=en tests/saetze.sh NEW_FOLDER tests/sentences.txt   # English sentences
```

The app also answers in the terminal: `GroovePilot.app/Contents/MacOS/GroovePilot --ask "Mute the bass"`.

German texts sit in the code. Their English versions are in `L("…", "…")` for the app and in
`ableton/GroovePilot/english.py` for Live. After changing the Python files, run `./install.sh` and restart Live.

---

GroovePilot is an independent project and is not affiliated with or endorsed by Ableton. Ableton and Live are trademarks of
Ableton AG.

Music theory tables and voicings are based on [Tonal](https://github.com/tonaljs/tonal) by danigb, MIT License; see [docs/THIRD-PARTY.md](docs/THIRD-PARTY.md).
