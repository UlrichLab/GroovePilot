# GroovePilot weiterbauen

Übergabe für alle, Mensch oder KI, die dieses Projekt fortführen. Bitte zuerst ganz lesen.

- **Teil 1 (Deutsch):** Ausgangslage, Ziel, alle Wünsche der Projektleitung mit Stand, Verlauf, offene Punkte.
- **Teil 2 (Englisch):** Aufbau, feste Regeln, Bauen und Testen.
- [`README.md`](README.md) erklärt die App aus Sicht der Nutzer.

Halte diese Datei aktuell. Die Projektleitung schreibt Deutsch, oft diktiert, mit „du“; antworte auf Deutsch. Rechne mit Hörfehlern:
„Crew Pilot“ = GroovePilot, „Trains“ = Chains, „Digitect 2“ oder „Tag 2“ = Digitakt II, „Weavy“ oder „Wi-Fi-Main“ = WeaveMind.

# Teil 1: Was wir bauen und warum

## Ausgangslage

Die Projektleitung (die Person, der dieses Projekt gehört) macht Musik mit Ableton Live 12 Suite auf einem Mac (Apple-Chip, 16 GB Arbeitsspeicher). Am Anfang stand „Punch In Pete“ für
Pro Tools, eine App, der man sagt, was sie klicken soll. Pro Tools ist nicht vorhanden, gewünscht war so etwas für Live. SMYLZ Producer war schon
installiert, ist aber eher zum Bauen ganzer Songs per Text da. Gewünscht war ein Werkzeug, **mit dem man sprechen kann**.

Von derselben Person stammt [PlugShelf](https://github.com/UlrichLab/PlugShelf), eine eigene App mit über 800 fertigen Effekt- und Instrumentenketten,
Live Analyzer (Spektrum über die Grafikkarte) und Frequenztabellen. GroovePilot soll mit ihr zusammenarbeiten.

## Ziel

Sprechen oder tippen, und GroovePilot erledigt die Arbeit in Live: anlegen, aufnehmen, editieren, arrangieren, mischen, mastern. Der Mensch trifft die
kreativen Entscheidungen. GroovePilot soll Live bis ins Detail kennen, ohne Handbuch, den Klang wirklich hören, Ratschläge geben und dabei
**schnell, sparsam und möglichst ohne Online-KI** arbeiten.

## Alle Wünsche und ihr Stand

✅ fertig · 🟡 teilweise oder noch nicht im echten Live geprüft · ⬜ offen

### Bedienung und Aussehen

| Wunsch | Stand |
| --- | --- |
| Mit dem Tool sprechen können, auch wenn Live vorne ist; Text geht genauso | ✅ Taste halten und sprechen oder tippen |
| Deutsch und Englisch, Sprache wählbar | ✅ Schalter DE/EN für Erkennung, Antworten und Fenster |
| Englischer, etwas humorvoller Name statt „Handsfrei“; nicht „No Hands“; Idee „Chefkoch“ auf lockerem Englisch | ✅ GroovePilot |
| Der alte Name soll überall weg, auch in Lives MIDI-Einstellungen | ✅ nicht wieder einführen |
| Cooles, minimalistisches Icon: Smiley mit Kochhaube, ohne die zwei Linien außen, mit dem Wort „Live“ | ✅ so freigegeben, nicht ändern |

### Können

| Wunsch | Stand |
| --- | --- |
| Liste mit über 1000 Studioaufgaben, abgeglichen mit dem, was GroovePilot kann | ✅ 1304 Aufgaben. Stand 26.12.: 706 ja, 138 teilweise, 164 noch nicht, 164 kein Weg bekannt, 132 sind Sache des Menschen. Die Liste liegt nur bei der Projektleitung; Gruppen und Ansichten sind darin noch nicht nachgetragen |
| Clips bearbeiten und verschieben, Marker, Aufnahmefunktionen | ✅ |
| VST-Plug-ins jeder Art laden und einstellen | ✅ laden; 🟡 einstellen nur, was das Plug-in in Live freigibt |
| Automation nach Wunsch anlegen und bearbeiten | 🟡 schreiben ja; vorhandene Kurven lesen oder löschen lässt Live nicht zu |
| Alles übernehmen, was LivePilot und live-agent-bridge können und wir nicht („baue bitte alles ein“) | ✅ die fünf vorgeschlagenen Bereiche: MIDI-Noten, Pegel, Presets und Samples, Szenen mit Takt- und Tonart, Racks und Pads. ⬜ nicht gebaut: siehe „Ideen“ |
| Einzelne Plug-ins auf Wunsch laden, schnell und ohne Umweg über PlugShelf | ✅ |
| Jeden Drum-Sound auf eine eigene Audiospur, alles in einer Gruppe | ✅ im echten Live mit 909-Kit |
| Eigene Spuren für Plug-ins mit mehreren Ausgängen. Beispiel Digitakt II von Elektron: Spur 1 trägt das Plug-in, dazu 16 Spuren (17 mit External In), Eingänge richtig gewählt, alles in einer Gruppenspur | ✅ im echten Live angelegt: 20 Ausgänge mit Delay, Reverb, Chorus und External Input. Von der Projektleitung als abgeschlossen betrachtet. 🟡 Ton ungeprüft, das Gerät war nicht angeschlossen |
| Vorbild sind die eigenen gespeicherten Digitakt-Sets: eine Gruppe mit Plug-in-Spur und Einzelspuren, schnell zu laden, mit den richtigen Einstellungen | ✅ Aufbau übernommen; diese Dateien nur lesen |
| Neue Spuren sofort scharf, damit man direkt aufnehmen kann | ✅ |
| Große Ansichten öffnen, Spuren optisch verbreitern, im Arrangement alle Spuren herausgezoomt auf einem Bildschirm | ✅ Breite, alles einpassen, große Ansicht, Gruppen; 🟡 Mixer-Teile, Vollbild und Größe der Oberfläche ungetestet |

### Wissen und Empfehlungen

| Wunsch | Stand |
| --- | --- |
| Jedes kleine Detail von Live kennen und Kombinationen verstehen | 🟡 eingebaute Artikel und Reglererklärungen; Lücken melden und ergänzen |
| Das Wissen steckt in der App, sie braucht kein Handbuch und verweist nicht darauf | ✅ |
| Jeden Parameter kennen und verstehen | 🟡 Lives eigene Geräte ja, fremde Plug-ins nur mit Namen und Werten |
| Empfehlungen geben | ✅ ändert erst nach einem Ja |

### Zusammen mit PlugShelf

| Wunsch | Stand |
| --- | --- |
| Den Song über PlugShelfs Analyzer hören | ✅ im echten Live mit leisem Testton geprüft |
| Chains suchen, erklären und direkt laden | 🟡 gebaut, Laden im echten Live ungetestet |
| Nicht nur Chains: denselben Spektrumanalyzer nutzen, um Dinge herauszuhören | ✅ keinen eigenen Analyzer bauen |
| Die einzelne Spur, die GroovePilot hört, gleichzeitig allein im Analyzer zeigen | 🟡 gebaut, im echten Live ungetestet |
| Im Tab „Freq Charts“ den Ist-Zustand als Kennlinie zeigen, zum Beispiel wenn es matschig klingt, und darüber durchscheinend, wie es nach Filter oder 2–3 dB Absenkung aussehen sollte | 🟡 gebaut, im echten Live ungetestet |
| **PlugShelf nichts wegnehmen.** Beide nutzen es gemeinsam, GroovePilot fügt nur hinzu | ✅ Eine erste Fassung verdeckte Funktionen in „Freq Charts“; das kam zu Recht nicht gut an |

### Sparsamkeit (aktueller Schwerpunkt)

| Wunsch | Stand |
| --- | --- |
| App effizienter, Wissensbasis eingebaut, **kaum Tokens** | 🟡 erster Schritt gebaut, Zahlen unten |
| In **Ebenen** arbeiten | ✅ Regeln → Gelerntes → KI mit passenden Themen → stärkeres Modell |
| Lokale KI mit möglichst wenig Ressourcen, die der Rechner verkraftet und die trotzdem gut arbeitet. Erst einmal geht es auch ohne | 🟡 Anbindung an Ollama gebaut, **noch nie mit einem echten Modell getestet** |
| Schalter zwischen lokaler KI und dem Online-Konto | ✅ unter dem Zahnrad |
| Das schon installierte Modell nutzen (9 Milliarden Parameter, 6,8 GB) | 🟡 wird automatisch gewählt; Tempo und Verständnis neben Live unbekannt |
| Docker-Container für die lokale KI | verworfen: Auf dem Mac erreicht ein Container die Grafikeinheit normalerweise nicht. Ollama läuft direkt |
| [Weft von WeaveMind](https://github.com/WeaveMindAI/weft) als Grundlage, weil ein anderes eigenes Projekt damit gut läuft | Prinzip übernommen, Laufzeit nicht eingebaut, siehe unten |

### Veröffentlichen und weiterarbeiten

| Wunsch | Stand |
| --- | --- |
| Auf GitHub als GroovePilot, ausführliche README, Tags, Icon, keine Nennung der KI | ✅ |
| Fertiger Download ohne private Spuren | ✅ Version 0.1, 0.7.0 und 0.7.1 |
| Mit einer anderen KI oder in einer Cloud-Umgebung weiterarbeiten können, mit allem Wissen | ✅ diese Datei |

## Die Ebenen

| Ebene | Was | KI-Kosten |
| --- | --- | --- |
| 1 | Feste Regeln für ganze Sätze: `Parser.swift` (Grundbefehle, Ansichten), `Quick.swift` und `Studio.swift` (Spuren, Clips, Noten, Geräte), `Everyday.swift` (Lautstärke ohne Zahl, Farben, Namen, Gruppen, Songteile, Fragen zum Set), `ChainCommands.swift`, `Drums.swift`, `MixRacks.swift` (PlugShelf und Drumkits). Liste für Nutzer: `Befehle.txt` | keine |
| 2 | `Habits.swift`: Sätze, die die KI einmal richtig verstanden hat. Spurnamen und eine einzelne Zahl sind austauschbar: aus „Nimm die Snare ein bisschen zurück“ folgt auch die Kick. „Rückgängig“ direkt danach vergisst den Satz. Löschen, Aufnehmen und Kreatives werden nie gelernt. Liegt in `learned.json` neben `assistant.json` | keine |
| 3 | `Context.swift` und `Brain.swift`: Die KI bekommt nur passende Regelthemen, ähnlich klingende Plug-ins und das Set ohne Standardwerte. Fehlt ihr etwas, fordert sie es mit `need` nach; die dritte Runde schickt alles | klein |
| 4 | Wissensartikel und das gründlichere Modell, nur für Fragen und schwierige Fälle | größer |

Ebene 3 und 4 laufen online oder, je nach Schalter, über `LocalAI.swift` auf dem Mac.

**Messung vom 27. Dezember**, 86 deutsche Sätze am simulierten Set, vorher 86 richtig, nachher 85 bis 86:

| | Vorher | Nachher |
| --- | --- | --- |
| Eingelesene Tokens je KI-Aufruf | rund 16.000 | rund 10.200 (−36 %) |
| KI-Aufrufe für die 86 Sätze | 83 | 85, weil manchmal nachgefordert wird |
| Antwort-Tokens je Aufruf | 392 | 438 |

Schneller wurde ein KI-Satz dadurch nicht messbar (etwa 4 Sekunden). Sofort geht nur, was Ebene 1 und 2 erledigen. Der Nutzen von Ebene 2 im Alltag ist
noch nicht gemessen.

**Warum Weft nicht eingebaut ist:** Es zerlegt eine Aufgabe in Knoten, von denen jeder nur den nötigen Kontext bekommt. Genau das machen die Ebenen jetzt in der App.
Weft selbst braucht Docker und eigene Hintergrunddienste, die jeder Nutzer mitinstallieren müsste. Wer es neu bewertet, sollte
erst zeigen, was es zusätzlich spart.

## Verlauf

**26. Dezember**
1. Vergleich von Punch In Pete und SMYLZ Producer, Wunsch nach einem Tool zum Sprechen, erste Fassung unter dem Namen „Handsfrei“.
2. Liste der Studioaufgaben; danach Clips, Marker, Aufnahme, Plug-ins und Automation. Ein Fehler beim Aufnehmen wurde behoben.
3. Wissen über Live in die App eingebaut, Empfehlungen mit Rückfrage.
4. Neuer Name und Icon.
5. LivePilot und live-agent-bridge am Quelltext geprüft (ausdrücklicher Wunsch: nichts Erfundenes), fünf Bereiche selbst gebaut.
6. Hören über PlugShelf, leise im echten Live getestet, die Testspur wieder gelöscht.
7. Umbenennung überall, zweite Sprache, Veröffentlichung mit Release 0.1.

**27. Dezember**

8. Chains, Frequenzwissen, Analyzer und Kennlinien mit PlugShelf; diese Übergabe für die Arbeit in der Cloud.
9. Nach der Beschwerde zu „Freq Charts“: Ergänzungen legen sich nur noch über das Vorhandene.
10. Drum-Sounds und Plug-in-Ausgänge auf eigene, scharfe Spuren in einer Gruppe; Ansichten.
11. Weft geprüft, Ebenen und Schalter für die lokale KI gebaut.

**27. Dezember, abends: 0.4.0, 0.4.1, 0.5.0, 0.6.0 und 0.7.0**

- 0.4.0 kam von einer anderen KI: Modus „0 Tokens“ (`Provider`, intern `Off`), viele feste Regeln, Chains nach Zweck, Drumkits, Mixracks aus PlugShelfs Messung, Mikrofon mit zwei Sprachen.
- 0.4.1 behebt Fehler daraus und ergänzt `Everyday.swift`. Behoben: Chain-Namen mit einem Zweckwort luden eine andere Chain; „namens“ landete im Markernamen; „überschreiben“ wurde nicht verstanden; „Hör …“ und „… Kette …“ kamen nicht bei der KI an; „Rückgängig“ nach Kits und Chains vergaß einen gelernten Satz; Kit-Texte gab es nur auf Deutsch; Text vor einer Sprechpause ging verloren.

- 0.5.0 schreibt Musik ohne KI: 152 Stile, 158 Akkordfolgen, 64 Skalen, 70 Instrumente, einzelne Stimmen und ganze Stücke mit Abschnitten, Clips und Markern auf mehreren Spuren. Alles sind Regeln und Tabellen, nichts ist gelernt. Geprüft mit Tests und am simulierten Set, noch nicht im echten Live und nicht nach Gehör. Kontakt-Presets über Lives Browser zu laden ist ebenfalls noch nicht erprobt.

- 0.6.0 bringt Voicings und Akkordwissen nach Tonal (MIT, siehe `docs/THIRD-PARTY.md`): 15 Voicings mit Stimmführung über die ganze Folge, 114 Akkordarten, 113 Skalen, 170 Folgen, Arpeggio-Reihenfolgen, euklidische Rhythmen und Fragen zu Akkorden. Jazz, Neo Soul und verwandte Stile spielen von selbst Rootless-Voicings. Geprüft mit Tests und am simulierten Set, nicht nach Gehör.

- 0.7.0 löscht Spuren und Gruppen per Satz mit Rückfrage (`Parser.deletion`) und macht aus einem Loop auf mehreren Spuren ein Arrangement (`LoopSong.swift` plant, `loopsong.py` kopiert). Am simulierten Set geprüft. `Updater.swift` sucht neue Versionen auf GitHub, fragt, prüft Prüfsumme, Signatur und Version, tauscht App und Live-Dateien und zeigt danach `docs/neues.json`. Namen der Online-Programme stehen nur noch lokal in `assistant.json`.
- 0.7.1 schreibt das Streichquartett neu (`Quartet.swift`). Anlass: Vier Stimmen spielten dieselben ganzen Noten parallel, weil „Quartett für Violine und Cello“ nicht verstanden wurde und an die KI ging. `QuartetTests` misst Rhythmus-Gleichheit, Parallelen und Kreuzungen.

**Regel für neue Sätze:** drei Ergebnisse. Kein Treffer geht an die nächste Regel und am Ende an die KI. Erkannt, aber so nicht möglich, bekommt eine Antwort (`Parser.note`). Gültig ist nur der ganze Satz mit eindeutigen Spuren. Immer auch Gegenbeispiele testen. Was Live im Zustand schon meldet, beantwortet `Parser.answer`.

**Noch ohne KI möglich, aber nicht gebaut:** Sends und Routing, Geräte entfernen und Regler setzen, Sidechain, zwei Befehle in einem Satz.

## Was als Nächstes ansteht

1. **Lokale KI wirklich messen**, mit Zustimmung der Projektleitung und wenn Live geschlossen ist: `GROOVEPILOT_LOCAL=1 tests/saetze.sh …`. Verständnis, Tempo und
   Arbeitsspeicher notieren. Das vorhandene Modell ist für 16 GB neben Live wohl zu groß; ein kleineres (höchstens 4 GB) braucht erst freien Platz auf
   der Platte und die Zustimmung zum Download. Apples eingebautes Modell meldete sich auf dem Mac als „noch nicht bereit“ und wäre eine Alternative ohne eigenen Download.
2. **Weiter sparen:** Das JSON-Schema mit allen Feldern geht noch bei jeder Anfrage mit, es ließe sich nach Themen aufteilen. Mehr häufige Sätze in den Parser.
   Themen in `Context.swift` nachschärfen, wo die KI nachfordern muss.
3. **Im echten Live prüfen:** Musik schreiben mit Klängen und Kontakt-Presets, nach Gehör; Chain laden, einzelne Spur im Analyzer, Kennlinie in „Freq Charts“, übrige Ansichten, Gruppieren direkt im selben Satz wie die Ausgänge,
   Ton der Einzelspuren, ein großes echtes Projekt, die Spracheingabe im Alltag.
4. **PlugShelf** (lokal inzwischen 0.16.0, mit den zwei Ergänzungen und der Messung ganzer Sets) veröffentlichen, wenn die Projektleitung es sagt.
5. Danach neue Version und Release von GroovePilot, wenn die Projektleitung es sagt.

**Ideen aus der Aufgabenliste und dem Vergleich, noch nicht gebaut:** Warp-Marker, Simpler und Slicing, Automation in Session-Clips, Tempowechsel, Geräte kopieren und an eine
bestimmte Stelle setzen, Gerätemodus wie Mitte/Seite, eigene Kurzbefehle, Geschmack merken, Plug-in-Zustände speichern und überblenden.

**Lizenzen der beiden Vergleichsprojekte:** live-agent-bridge steht unter MIT, LivePilot unter BSL. Aus LivePilot keinen Code übernehmen.

# Part 2: How it is built

## Standing decisions

- **The repository is public.** No names of AI products or their makers (except Ollama, which users of the local AI must install) in code, texts, commits or release notes, and no
  co-author or "generated with" lines. No real names, mail addresses, user names or paths of a Mac, no keys.
- Commit as `GroovePilot <230053256+UlrichLab@users.noreply.github.com>`.
- Push, open pull requests and publish releases only when the owner asks for it.
- The AI program is set up outside the repository, in `~/Library/Application Support/GroovePilot/assistant.json`.
- Never change, restart or reinstall the owner's Live or PlugShelf while they work in it. Ask first. Try out loading racks only
  in an empty set they opened for it, on a scratch track.
- Advice never changes a set by itself; deleting always asks first. Actions report what Live really shows afterwards, not what was wished for.
- Single plug-ins are loaded by GroovePilot directly. PlugShelf is for chains, analysis and frequency knowledge.
- Additions to PlugShelf only add. Never hide, change or replace what is there, and leave no test data on the owner's screen.
- The owner's own sets and templates are only read. Downloads (models too) need their yes, with source and size.
- Report only what was checked. Say plainly what was not tried in a real Live or not heard.
- GroovePilot uses PlugShelf's analyzer and does not get one of its own.

## How it fits together

```
sentence ─ Parser (rules) ─────────────┐
        ├─ Habits (learned sentences) ─┤
        └─ Brain + Context ────────────┴─ Assistant ─ Bridge ─ TCP, JSON lines ─ control surface in Live
                                            ├─ Ears / Chains ─ HTTP 127.0.0.1:47900 ─ PlugShelf
                                            └─ Knowledge (built-in articles)
```

| File | What it does |
| --- | --- |
| `app/Sources/GroovePilotCore/Assistant.swift` | The way from sentence to answer: look-ups, second AI call, confirmation, chain lists, listening |
| `…/Parser.swift` | Clear commands without AI |
| `…/Habits.swift` | Sentences learned from the AI; the lists there say what may be learned |
| `…/Context.swift` | Topics of the prompt with the words that call for them, shortlist of plug-ins, shortened set |
| `…/Brain.swift` | Prompt, JSON schema and the list of allowed operations, call of the AI program |
| `…/LocalAI.swift` | The same request to Ollama on `127.0.0.1:11434`; picks the largest model up to a quarter of the memory, else the smallest |
| `…/Theory.swift` | Scales, chords, numerals (`V7/ii`, `IV^3` for an inversion, `V7@1` over a pedal), spelling, seeded dice |
| `…/Styles.swift` | Tables: progressions, drum patterns, bass and chord figures, styles. A new style is one row; its extra progressions go into `more` |
| `…/Orchestra.swift` | Instruments with ranges and Live sounds, ensembles with the role of every seat |
| `…/Composer.swift` | Writes notes: four-part voices, chords, bass, tune, drums, MIDI file |
| `…/ChordTypes.swift` | Chord symbols, their notes and other spellings |
| `…/Voicing.swift` | Voicings: templates per chord family, spacings, low interval limits, best path through all chords, usual voicing of a style. A new voicing is one row in `styles` and its `forms` |
| `…/Harmony.swift` | Questions about chords: notes, names, matching scales, tensions, substitutes, borrowed chords |
| `…/Form.swift` | Families of styles, sections of a whole piece, inner voices, ostinato, acid lines, rolls, chords for the other mode |
| `…/Muse.swift` | Sentence to `MusicWish`, wish to parts, parts to operations; questions about music. The whole sentence must be understood, else it returns nil |
| `…/LoopSong.swift` | Loop to song: reads the sentence, finds out what each track is, plans the sections, asks. The copying is `op_arrange_loop` in `ableton/GroovePilot/loopsong.py` |
| `…/Quartet.swift` | String quartet with four lines of their own: textures by phrase, imitation, clean-up of parallels |
| `…/Updater.swift` | New versions: check, install, what is new. `--check-update` in the terminal shows what it finds |
| `…/Kontakt.swift` | Finds the owner's Kontakt presets by name. Never put anybody's library list into the repo |
| `…/LiveWindow.swift` | What only Live's window offers: grouping, track widths, zoom |
| `…/Bridge.swift` | Connection to Live; port and key are in `~/Library/Application Support/GroovePilot/bridge.json` |
| `…/Ears.swift` | Listening through PlugShelf, its Live Analyzer and Freq Charts |
| `…/Chains.swift` | Finds, explains and builds PlugShelf's chains; its knowledge of frequencies and instruments |
| `app/Sources/GroovePilot/` | Window, talk key, speech |
| `ableton/GroovePilot/ops.py`, `arrange.py`, `cut.py`, `music.py` | Operations in Live, each a method `op_<name>` |
| `ableton/GroovePilot/bridge.py`, `surface.py` | Server inside Live |
| `knowledge/themen.json`, `regler.json` | Articles about Live and explanations of its controls (German) |

**A new operation** needs: `op_<name>` in Python, its name and a paragraph in `Brain.swift` (new fields in the schema too),
English texts in `english.py`, its place in a topic of `Context.swift` (a paragraph without a topic goes along with every request), a test in `tests/test_ableton.py`, and a sentence in `tests/*.txt`.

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
python3 tests/test_ableton.py          # simulated Live, 20 seconds
swift test --package-path app          # app logic; two PlugShelf tests are skipped without it
./build.sh                             # GroovePilot.app
```

These three work on any Mac, also in the cloud. The rest needs the owner's Mac:

| Needs | Test |
| --- | --- |
| The AI program | `tests/saetze.sh NEW_FOLDER [FILE]`: whole sentences against a simulated Live. Files: `saetze`, `musik`, `ausgaenge`, `ansichten`, `fragen` (German), `sentences` (with `GROOVEPILOT_LANG=en`) |
| AI program and PlugShelf | `python3 tests/shelf_probe.py 47966 &`, then `PLUGSHELF_URL=http://127.0.0.1:47966 tests/saetze.sh NEW_FOLDER tests/chains.txt` (`chains_en.txt` in English). The probe only pretends to build racks |
| PlugShelf | `SHELF_PROBE=1 swift test --package-path app` |
| Live | `python3 tests/live.py '{"cmd": "state"}'` |

Without the AI program, `GroovePilot --ask "Mute the bass"` still answers simple commands against `tests/testset.py`
(environment: `GROOVEPILOT_INFO`, `GROOVEPILOT_LANG`, `GROOVEPILOT_ASSISTANT`, `PLUGSHELF_URL`).

For the layers: `GROOVEPILOT_USAGE=FILE` writes a line with the tokens of every AI call. `GROOVEPILOT_LEARNED=FILE` keeps learned sentences there
(with a simulated set nothing is learned otherwise). `GROOVEPILOT_LOCAL=1` uses the local AI, `GROOVEPILOT_OLLAMA` its address;
`tests/ollama_probe.py` stands in for it without a model.

AI answers vary: a sentence that fails once is worth a second run, but look for a cause in the code first.
After changing Python files run `./install.sh`; `python3 tests/live.py '{"cmd": "reload"}'` loads them without restarting Live.
Release: raise the version in `build.sh`, write what is new into `docs/neues.json` (German and English, shown in the app), run `./release.sh` (it stops when it finds traces of the Mac), then create the release. The updater in the app only accepts tag `v<version>` with the file `GroovePilot-<version>-mac.zip` as made by the script, so keep both names.

## State on 27 December 2026

Version 0.7.1 is released. 0.7.0 was the first one that updates itself, 0.1 came before it. Results of the last run: 46 Python tests and 85 Swift tests pass
(2 more need PlugShelf). The sentence lists that need an AI were last run before 0.4: `saetze` 57/57, `musik` 28/29, `ansichten` 8/8, `ausgaenge` 6/6,
`sentences` 19/19, `chains_en` 4/4, `fragen` 19/20, `chains` 10/12.

AI answers vary, so a failed sentence was repeated with the version before the layers. These vary there just as much: "Such ein Preset mit Pluck"
(loads at once instead of listing), "Wo sitzt bei der Snare das Matschige …" (listens instead of answering), "Lad mir eine Mastering-Kette …" (asks before
loading). **One kind of mistake is new with the topics:** if a word is missing in `Context.swift`, the AI may use a wrong function instead of asking for the topic.
That happened with "menschlicher" (humanize) and is fixed. When a sentence suddenly fails, look there first.

Details of the open points, and what we learned:

1. The two additions to PlugShelf (`/api/analyzer` with `alone` and `values`, `/api/freq`) run on the owner's Mac as 0.15.0, but are not
   on GitHub yet. In Freq Charts they only lie over the map; nothing of PlugShelf may be hidden or changed for them.
2. Not tried in a real Live yet: loading a chain, and the single track in the analyzer while listening.
3. `split_pads` (an audio track for every sound of a Drum Rack) works in a real Live 12 (909 Core Kit, 16 sounds; inputs read back with
   `{"cmd": "inputs"}`). Live tells chains apart by name only, so the chains get names of their own while the inputs are set. Not checked by ear yet.
4. `LiveWindow.swift` does what Live only offers in its window: grouping (`"group"` in the answer of `run`) and part of the `view` action
   (`"window"`). It works through macOS accessibility. All tried in a real Live 12 with German menus. What we learned:
   - Rows of the track list carry a state behind the name: `Track 1, Aufnahmebereit`.
   - Menu commands reach the tracks only while the list has the focus. A track that is selected already gets switched off: select another first.
   - `AXEnabled` of a menu item is stale until its menu opens. Check the result instead.
   - A drag only works while Live is in front, sent as a real mouse event. It adds the same amount to all selected tracks.
     Widths below 74 points snap to 48 or 23.
   - Not tried yet: `mixer`, `inputs`, `sends`, `returns`, `overview`, `fullscreen` and `size` in a real Live.
   - The app is signed ad hoc, so every new build needs the Accessibility permission again.
5. `split_outputs` (an audio track for every output of a plug-in, one group of all) works in a real Live 12 with Digitakt II: 20 outputs
   (16 tracks, delay, reverb, chorus, external input), inputs read back. Not checked by ear. Live names them
   `Track 1-Digitakt II`, inside a rack `Instrument Rack | Digitakt II | Track 1-Digitakt II`. The plug-in's track stays in the group and
   keeps its main output, as in the owner's own sets. New tracks are armed.
6. Group, return and main tracks raise an error for `arrangement_clips`: always read clips with `util.clips_of`.

Limits set by Live's interface (no saving or exporting, no freezing, no reading of existing automation …) are listed in the README.
