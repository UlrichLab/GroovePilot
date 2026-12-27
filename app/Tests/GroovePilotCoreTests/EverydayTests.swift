import XCTest
@testable import GroovePilotCore

final class EverydayTests: XCTestCase {
    let st: JSON = ["tracks": [["id": "0", "name": "DRUMS", "kind": "group", "db": "0.0 dB", "pan": 0, "mute": false, "solo": false, "devices": [String]()],
                               ["id": "1", "name": "Kick", "kind": "audio", "group": "0", "db": "-3.0 dB", "pan": -20, "mute": true, "solo": false, "arm": true, "devices": ["EQ Eight"]],
                               ["id": "2", "name": "Snare", "kind": "audio", "group": "0", "db": "-6.0 dB", "pan": 0, "mute": false, "solo": true, "arm": false, "devices": [String]()],
                               ["id": "3", "name": "Bass", "kind": "midi", "db": "-inf dB", "pan": 0, "mute": false, "solo": false, "arm": false, "devices": ["Drift", "Utility"]],
                               ["id": "4", "name": "Pad", "kind": "midi"], ["id": "5", "name": "Pad", "kind": "midi"], ["id": "M", "name": "Main"]] as [JSON],
                    "selected_track": "1", "tempo": 120, "signature": "4/4", "bar": 20, "song_end_bar": 65, "scale": "A Minor", "loop": ["on": true, "bar": 9, "bars": 8] as JSON,
                    "scenes": [["n": 1, "name": "Intro"], ["n": 2, "name": ""]] as [JSON],
                    "locators": [["name": "Intro", "bar": 1], ["name": "Strophe", "bar": 9], ["name": "Refrain 1", "bar": 17], ["name": "Drop", "bar": 33], ["name": "Refrain 2", "bar": 49]] as [JSON]]
    lazy var p = Parser(state: st)

    func check(_ s: String, _ want: JSON?, line: UInt = #line) {
        let got = p.parse(s)
        if let want { XCTAssertEqual(got.map { $0.map { $0 as NSDictionary } }, [want as NSDictionary], s, line: line) } else { XCTAssertNil(got, s, line: line) }
    }
    func testVolume() {
        for (s, v) in ["Bass leiser": -2.0, "Mach den Bass lauter": 2, "Bass etwas leiser": -1.5, "Mach den Bass ein bisschen lauter": 1.5, "Bass deutlich leiser": -4, "Bass einen Tick lauter": 1, "Mach den Bass noch etwas leiser": -1.5,
                       "Turn the bass down": -2, "Turn down the bass a bit": -1.5, "Make the bass a lot louder": 4, "Kannst du den Bass etwas leiser machen?": -1.5, "Bass elf dB leiser": -11, "Bass 2 dB leiser machen": -2] {
            check(s, ["op": "volume", "tracks": ["3"], "change_db": v])
        }
        check("Kick und Snare etwas lauter", ["op": "volume", "tracks": ["1", "2"], "change_db": 1.5])
        check("Bass zwanzig links", ["op": "pan", "tracks": ["3"], "number": -20.0])
        check("Bass fünfundzwanzig rechts", ["op": "pan", "tracks": ["3"], "number": 25.0])
        for s in ["Pad leiser", "Die Noten im Bass leiser", "Bass leiser?", "Bass leiser und Kick stumm", "Soll der Bass leiser", "Alles außer Bass leiser"] { check(s, nil) }
    }
    func testTracks() {
        check("Kick blau", ["op": "color", "tracks": ["1"], "color": "blue"])
        check("Färbe Kick und Snare rot", ["op": "color", "tracks": ["1", "2"], "color": "red"])
        check("Color track Bass blue", ["op": "color", "tracks": ["3"], "color": "blue"])
        check("Mach den Clip grün", ["op": "clip_color", "color": "green"])
        check("Benenne Kick in Bassdrum um", ["op": "rename", "tracks": ["1"], "name": "Bassdrum"])
        check("Rename track Bass to Sub Bass", ["op": "rename", "tracks": ["3"], "name": "Sub Bass"])
        check("Gruppiere Kick und Snare", ["op": "group_tracks", "tracks": ["1", "2"]])
        check("Gruppiere Kick und Snare als Schlagzeug", ["op": "group_tracks", "tracks": ["1", "2"], "name": "Schlagzeug"])
        check("Mach aus Kick und Snare eine Gruppe namens Beat", ["op": "group_tracks", "tracks": ["1", "2"], "name": "Beat"])
        check("Nächste Spur", ["op": "select_track", "tracks": ["2"]])
        check("Vorherige Spur", ["op": "select_track", "tracks": ["0"]])
        check("Alle Spuren unscharf", ["op": "disarm", "tracks": ["1"]])
        check("Unmute all tracks", ["op": "unmute", "tracks": ["1"]])
        for s in ["Benenne Pad in Fläche um", "Gruppiere Kick", "Gruppiere Kick und Gitarre", "Färb alle Refrain-Clips orange", "Benenne Kick in Bumm um und lösche Snare", "Benenne Main in Summe um"] { check(s, nil) }
    }
    func testDeleteTracks() {
        for s in ["Lösch die Spur Bass", "Lösche die Bass-Spur", "Entferne die Spur Bass", "Bitte lösch die Spur Bass!", "Kannst du die Spur Bass löschen?", "Die Bass-Spur löschen", "Delete track Bass", "Delete the Bass track", "Remove the track Bass"] {
            check(s, ["op": "delete_track", "tracks": ["3"]])
        }
        check("Lösch die Spuren Kick und Bass", ["op": "delete_track", "tracks": ["1", "3"]])
        check("Lösch die Gruppe Drums", ["op": "delete_track", "tracks": ["0"]])
        check("Lösch die ausgewählte Spur", ["op": "delete_track", "tracks": ["1"]])
        check("Delete the selected track", ["op": "delete_track", "tracks": ["1"]])
        check("Lösch den Clip", ["op": "delete_clip"])
        for s in ["Lösch den Bass", "Lösch alle Spuren", "Lösch die Spuren", "Lösch die Spur Pad", "Lösch die Spur Klavier", "Lösch die Spur Main", "Lösch die Spur Bass nicht", "Lösch die Spur Bass und mach Kick leiser",
                  "Lösch den Clip auf der Bass-Spur", "Lösch die Clips von der Spur Bass", "Lösch alle Spuren außer Bass", "Lösch die Automation der Bass-Spur"] { check(s, nil) }
        let now = Language.current; Language.current = "de-DE"; defer { Language.current = now }
        XCTAssertTrue(p.note("Lösch die Spur Pad", strict: true)?.contains("heißen 2 Spuren") == true)
        XCTAssertTrue(p.note("Lösch die Spur Klavier", strict: true)?.contains("keine Spur") == true)
        XCTAssertTrue(p.note("Lösch die Spur Main", strict: true)?.contains("nur normale") == true)
        XCTAssertTrue(p.note("Lösch die Spuren Drums und Bass", strict: true) == nil)
        for s in ["Lösch alle Spuren", "Lösch den Clip auf der Bass-Spur", "Lösch die Spur Bass"] { XCTAssertNil(p.note(s, strict: true), s) }
        let two = Parser(state: ["tracks": [["id": "0", "name": "Drums", "kind": "group"], ["id": "1", "name": "Kick", "kind": "audio", "group": "0"], ["id": "R0", "name": "Hall"]] as [JSON]])
        XCTAssertNil(two.parse("Lösch die Gruppe Drums")); XCTAssertTrue(two.note("Lösch die Gruppe Drums", strict: true)?.contains("mindestens eine") == true); XCTAssertNotNil(two.parse("Lösch die Spur Kick"))
        XCTAssertEqual(p.inside(["0"]).compactMap { $0["name"] as? String }, ["Kick", "Snare"])
    }
    func testParts() {
        check("Geh zur Strophe", ["op": "goto", "bar": 9.0])
        check("Spring zum Verse", ["op": "goto", "bar": 9.0])
        check("Geh zum zweiten Refrain", ["op": "goto", "bar": 49.0])
        check("Geh zum 2. Refrain", ["op": "goto", "bar": 49.0])
        check("Geh zu Refrain 1", ["op": "goto", "bar": 17.0])
        check("Go to the last chorus", ["op": "goto", "bar": 49.0])
        check("Spiel ab dem Drop", ["op": "play", "bar": 33.0])
        check("Play from bar 17", ["op": "play", "bar": 17])
        check("Loop die Strophe", ["op": "loop", "bar": 9.0, "bars": 8.0])
        check("Loop den letzten Refrain", ["op": "loop", "bar": 49.0, "bars": 16.0])
        check("Mach den Loop doppelt so lang", ["op": "loop", "bar": 9, "bars": 16.0])
        check("Geh zum Anfang", ["op": "goto", "bar": 1])
        check("Benenn den Marker Drop in Drop 1 um", ["op": "rename_marker", "name": "Drop", "to_name": "Drop 1"])
        check("Setz einen Marker namens Outro bei Takt 81", ["op": "set_marker", "name": "Outro", "bar": 81])
        check("Set a marker called Bridge at bar 40", ["op": "set_marker", "name": "Bridge", "bar": 40])
        check("Setz einen Marker bei Takt 73", ["op": "set_marker", "bar": 73])
        check("Setz einen Marker Bridge", ["op": "set_marker", "name": "Bridge"])
        for s in ["Geh zum Refrain", "Loop den Clip zwei Takte lang", "Setz Marker bei Takt 73 Hook und bei Takt 89 Ende", "Setz einen Marker auf die Snare", "Geh zum dritten Refrain"] { check(s, nil) }
        XCTAssertTrue(p.note("Geh zum Refrain", strict: false)?.contains("49") == true)
        XCTAssertNil(p.note("Geh zur Bridge", strict: false)); XCTAssertNotNil(p.note("Geh zur Bridge", strict: true)); XCTAssertNil(p.note("Bass leiser", strict: true))
    }
    func testAnswers() {
        let now = Language.current; Language.current = "de-DE"; defer { Language.current = now }
        for (q, a) in ["Welche Spuren sind stumm?": "Kick", "Welche Spuren sind auf Solo?": "Snare", "Welche Spur ist scharf?": "Kick", "Welche Effekte liegen auf dem Bass?": "Bass: Drift · Utility", "Was ist auf der Snare?": "Snare: keine Geräte",
                       "Wie laut ist die Kick eingestellt?": "Kick: -3.0 dB, 20 links, stumm", "What is the volume of the Snare?": "Snare: -6.0 dB, Mitte", "Welche Tonart?": "A Minor", "Wo bin ich?": "Takt 20 · Refrain 1", "Wie lang ist der Song?": "64 Takte, 2:08 min beim jetzigen Tempo",
                       "Welche Szenen gibt es?": "1 Intro · 2", "What tempo?": "120 BPM", "Wie viele Spuren gibt es?": "5 Spuren in 1 Gruppe", "Was ist in der Gruppe Drums?": "DRUMS: Kick · Snare"] { XCTAssertEqual(p.answer(q), a, q) }
        for q in ["Wie laut ist der Bass?", "Was ist auf dem Pad?", "Welche Effekte passen auf den Bass?", "Was ist Solo?", "Wo stelle ich den Vorzähler ein?", "Bass leiser"] { XCTAssertNil(p.answer(q), q) }
        check("Wie laut ist der Bass gerade?", ["op": "levels", "tracks": ["3"]])
    }
    func testOverwrite() {
        check("Kopier den Clip auf Takt 33, überschreiben ist okay", ["op": "duplicate_clip", "to_bar": 33, "overwrite": true])
        check("Bass stumm, überschreiben ist okay", nil)
    }
    func testChains() {
        XCTAssertEqual(ChainCommand.parse("Lade die Clean Pop Vocal Chain auf Lead Vocal"), .named("Clean Pop Vocal", "Lead Vocal"))
        XCTAssertEqual(ChainCommand.parse("Lade die Radio Vocal Chain auf Lead Vocal"), .named("Radio Vocal", "Lead Vocal"))
        XCTAssertEqual(ChainCommand.parse("Lade die warme Vocal-Chain auf Lead Vocal"), .purpose("warm", "warme Vocal", "Lead Vocal"))
        XCTAssertEqual(ChainCommand.parse("Nimm die zweite Chain auf Bass"), .load(2, "Bass"))
        XCTAssertEqual(ChainCommand.parse("Lade die Chain auf Bass"), .invalid)
        XCTAssertNil(ChainCommand.parse("Lad mir eine Mastering-Kette auf den Master, laut aber sauber"))
        XCTAssertNil(ChainCommand.parse("Hör auf")); check("Hör auf", ["op": "stop"])
    }
    func testKnowledgeAndKits() {
        for q in ["Wissen: Bell Filter", "Wissen: Triangle LFO", "Wissen: Bell", "Wissen: Compressor Attack"] { XCTAssertNil(DrumGuide.read(q), q) }
        for q in ["Wissen: Open Hat", "Wissen: Ride", "Wissen: Drums", "Help 909 ride", "Tips for hi-hats"] { XCTAssertNotNil(DrumGuide.read(q), q) }
        XCTAssertEqual(DrumGuide.machine.keys.sorted(), DrumGuide.machineEnglish.keys.sorted()); XCTAssertEqual(DrumGuide.tips.count, DrumGuide.tipsEnglish.count)
        XCTAssertEqual(Drums.german("Prepare 909 from Drumkit"), "909 vorbereiten aus Drumkit"); XCTAssertEqual(Drums.german("prepare 808"), "808 vorbereiten")
        XCTAssertEqual(Drums.german("909 inputs: Kick=1"), "909 Eingänge: Kick=1"); XCTAssertEqual(Drums.german("Prepare the mix"), "Prepare the mix")
    }
    func testTranscriptSurvivesPause() {
        var t = Transcript()
        for x in ["Mach", "Mach den Bass", "Mach den Bass etwas", "lei", "leiser"] { t.hear(x) }
        XCTAssertEqual(t.text, "Mach den Bass etwas leiser")
        var u = Transcript(); for x in ["Kick stumm bitte", "Kick stumm"] { u.hear(x) }
        XCTAssertEqual(u.text, "Kick stumm")
    }
}
