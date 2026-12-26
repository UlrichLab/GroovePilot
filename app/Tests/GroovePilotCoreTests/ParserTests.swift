import XCTest
@testable import GroovePilotCore

final class ParserTests: XCTestCase {
    let p = Parser(state: ["tracks": ["DRUMS", "Kick", "Snare", "Hi-Hats", "Bass", "Lead Vocal", "Pad 1", "Pad 1"].enumerated().map { ["id": "\($0)", "name": $1] }])
    func check(_ s: String, _ want: JSON?, line: UInt = #line) {
        let got = p.parse(s)
        if let want { XCTAssertEqual(got.map { $0.map { $0 as NSDictionary } }, [want as NSDictionary], s, line: line) } else { XCTAssertNil(got, s, line: line) }
    }
    func testInstant() {
        check("Mach die Drums stumm.", ["op": "mute", "tracks": ["0"]])
        check("Mute die Kick und den Bass", ["op": "mute", "tracks": ["1", "4"]])
        check("Snare nicht mehr stumm", ["op": "unmute", "tracks": ["2"]])
        check("Bass zwei dB leiser", ["op": "volume", "tracks": ["4"], "change_db": -2.0])
        check("Mach den Bass um 1,5 dB lauter", ["op": "volume", "tracks": ["4"], "change_db": 1.5])
        check("Lead Vocal auf minus 6 Dezibel", ["op": "volume", "tracks": ["5"], "db": -6.0])
        check("Hihat 30 links", ["op": "pan", "tracks": ["3"], "number": -30.0])
        check("Solo Lead Vocal", ["op": "solo", "tracks": ["5"]])
        check("Tempo auf 126", ["op": "tempo", "number": 126.0])
        check("Loop Takt 9 bis 16", ["op": "loop", "bar": 9, "bars": 8])
        check("Geh zu Takt 33", ["op": "goto", "bar": 33])
        check("Rückgängig", ["op": "undo"])
        check("Starte Szene 3", ["op": "fire_scene", "scene": "3"])
        check("Übersteuert etwas?", ["op": "levels"])
        check("Stell den Takt auf 3/4", ["op": "signature", "value": "3/4"])
        check("Stoppe alle Clips", ["op": "stop_clips"])
        check("Metronom aus", ["op": "metronome", "on": false])
        check("Stopp!", ["op": "stop"])
        check("Kopier den Clip auf Takt 33", ["op": "duplicate_clip", "to_bar": 33])
        check("Verschieb den Clip auf Takt 9", ["op": "move_clip", "to_bar": 9])
        check("Dupliziere den Clip", ["op": "duplicate_clip"])
        check("Lösch den Clip", ["op": "delete_clip"])
        check("Nächster Marker", ["op": "next_marker"])
        check("Punch von Takt 9 bis 12 ein", ["op": "punch", "side": "both", "bar": 9, "bars": 4])
        check("Benenne den Clip in Strophe 1 um", ["op": "clip_rename", "name": "Strophe 1"])
        check("Schalt das Metronom ein", ["op": "metronome", "on": true])
        check("Setz einen Marker", ["op": "set_marker"])
    }
    func testEverythingElseGoesToTheLanguageModel() {
        for s in ["Mach alles außer Kick stumm", "Pad 1 stumm", "Setz einen Compressor auf den Bass", "Kick und Gitarre stumm",
                  "Mach die Snare etwas lauter", "Bass 2 dB leiser und Kick stumm", "Bass -2 dB leiser", "Setz einen Marker Refrain bei Takt 33", "Lösch den Clip auf dem Bass", "Clip stumm", "Benenne den Clip auf dem Bass in Hook um"] { check(s, nil) }
    }
    func testRecordingNeedsClearWords() {
        for t in ["Starte die Aufnahme", "Aufnahme", "Nimm jetzt auf", "Nimm ab Takt 9 auf", "Ich will jetzt aufnehmen", "Mach die Vocals scharf und starte die Aufnahme"] {
            XCTAssertTrue(Assistant.asksToRecord(t), t)
        }
        for t in ["Füg einen neuen Take hinzu", "Stell Punch-In von Takt 9 bis 12", "Schalt die Aufnahmequantisierung aus", "Schalt die Vocals scharf",
                  "Mach die Aufnahme 4 dB lauter", "Nimm den Hall auf die Vocals", "Markier den besten Take"] { XCTAssertFalse(Assistant.asksToRecord(t), t) }
    }
}

final class KnowledgeTests: XCTestCase {
    func testSearchAndDevices() {
        let k = Knowledge(topics: [.init(title: "Warp Modes", terms: ["Complex Pro", "strecken"], text: "Für ganze Songs.")],
                          controls: ["Compressor": [.init(controls: ["Ratio (1 : 1 .. inf : 1, default 2 : 1)"], text: "Stärke der Kompression.", sure: true)],
                                     "EQ Eight": [.init(controls: ["1 Gain A (-15 dB .. 15 dB, default 0 dB)", "1 Gain B (-15 dB .. 15 dB, default 0 dB)"], text: "Anheben oder absenken.", sure: true)]])
        XCTAssertEqual(k.search(["complex pro"]).map(\.title), ["Warp Modes"])
        XCTAssertEqual(k.search(["Compressor Ratio"]).first?.title, "Compressor: Ratio")
        XCTAssertFalse(k.devices(in: "der compressor").contains("Stärke"))
        XCTAssertTrue(k.devices(in: "der compressor", explained: 1).contains("Stärke"))
        XCTAssertFalse(k.devices(in: "eq eight").contains("Gain B"))
        XCTAssertEqual(k.search(["qqqq"]).count, 0)
    }
    func testQuestions() {
        for t in ["Wie funktioniert Warp?", "Die Vocals klingen dumpf, was empfiehlst du?", "Soll ich den Bass komprimieren?", "Hast du einen Tipp für die Snare"] { XCTAssertTrue(Assistant.isQuestion(t), t) }
        for t in ["Kannst du den Bass leiser machen?", "Mach die Vocals wärmer", "Wirf den Hall raus"] { XCTAssertFalse(Assistant.isQuestion(t), t) }
    }

    /// Same numbers as songZones in PlugShelf's web/analysis-song.js for this curve and the style "electronic".
    func testBalanceLikePlugShelf() {
        let curve = (0..<120).map { i -> Double in -30 - 0.35 * Double(i) + 6 * sin(Double(i) / 7) }
        let got = Ears.balance(curve, Ears.target("electronic")).map { $0.1 }
        for (a, b) in zip(got, [8.10, -4.30, -3.80, 4.41, 0.06, 0.50, 6.52, 4.45]) { XCTAssertEqual(a, b, accuracy: 0.01) }
        XCTAssertEqual(got.count, 8)
    }

    func testEnglish() {
        let p = Parser(state: ["tracks": [["id": "0", "name": "Bass"], ["id": "1", "name": "Drums"]], "selected_track": "0"])
        func op(_ t: String) -> String { (p.parse(t)?.first).map { a in (a["op"] as! String) + ((a["tracks"] as? [String]).map { " " + $0.joined(separator: ",") } ?? "") + ((a["change_db"] as? Double).map { " \($0)" } ?? "") + ((a["number"] as? Double).map { " \($0)" } ?? "") + ((a["on"] as? Bool).map { " \($0)" } ?? "") } ?? "-" }
        for (t, w) in ["Mute the bass and the drums": "mute 0,1", "Unmute the bass": "unmute 0", "Turn the bass down two decibels": "volume 0 -2.0", "Turn up the drums by 3 dB": "volume 1 3.0",
                       "Can you make the bass 1.5 dB quieter?": "volume 0 -1.5", "Set the tempo to 124": "tempo 124.0", "Turn the metronome off": "metronome false", "Solo the drums": "solo 1", "Pan the bass 20 percent left": "pan 0 -20.0",
                       "Loop bars 5 to 8": "loop", "Go to bar nine": "goto", "Turn the loop off": "loop false", "Go to the next marker": "next_marker", "Undo that": "undo", "Set the time signature to 3/4": "signature", "All solos off": "unsolo",
                       "Make the vocals warmer": "-", "Turn the bass down": "-"] { XCTAssertEqual(op(t), w, t) }
    }

    func testEqualizerMoves() {
        let p = { (n: String, v: String) -> JSON in ["op": "param", "tracks": ["3"], "device": "EQ Eight", "param": n, "value": v] }
        let m = Ears.moves([p("3 Filter On A", "On"), p("3 Filter Type A", "Bell"), p("3 Frequency A", "1,2 kHz"), p("3 Gain A", "-2.5 dB"), p("3 Resonance A", "1.4"), p("1 Filter Type A", "Low Cut 48dB"), p("1 Frequency A", "90 Hz"), p("4 Gain A", "2 dB"),
                            ["op": "param", "tracks": ["5"], "device": "EQ Eight", "param": "2 Gain A", "value": "3 dB"]], track: "3")
        XCTAssertEqual(m.count, 2)
        XCTAssertEqual(m[0]["kind"] as? String, "lowcut"); XCTAssertEqual(m[0]["hz"] as? Double, 90)
        XCTAssertEqual(m[1]["hz"] as? Double, 1200); XCTAssertEqual(m[1]["gain"] as? Double, -2.5); XCTAssertEqual(m[1]["q"] as? Double, 1.4)
    }
}
