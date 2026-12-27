import XCTest
@testable import GroovePilotCore

final class StudioTests: XCTestCase {
    let p = Parser(state:["tracks":[["name":"Bass","id":"0"],["name":"Pad","id":"1"],["name":"Pad","id":"2"]]])
    func testStudioActions() {
        let cases = [
            "Erstelle eine MIDI-Spur namens Bass":"create_track","Benenne Spur Bass in Sub Bass um":"rename",
            "Setz einen Marker Refrain bei Takt 33":"set_marker","Erstelle eine Szene namens Intro":"create_scene",
            "Wähle die Spur Bass aus":"select_track","Dupliziere Spur Bass":"duplicate_track","Monitoring Bass auto":"monitor",
            "Neue Take-Lane für Bass":"add_take_lane","Färbe Spur Bass blau":"color","Färbe Clip rot":"clip_color",
            "Setz einen Compressor auf den Bass":"insert_device","Lade EQ Eight auf Bass":"insert_device","Utility auf Bass aus":"device_off",
            "Utility auf Bass an":"device_on","Erstelle einen MIDI-Clip auf Bass ab Takt 9 für 4 Takte":"create_clip",
            "Teile den Clip bei Takt 5":"split_clip","Quantisiere den Clip auf 1/16 mit 80 Prozent":"quantize",
            "Clip 2 Halbtöne hoch":"transpose","Clip-Gain auf minus 3 dB":"clip_gain","Warp an":"warp","Clip-Loop aus":"clip_loop",
            "Overdub aus":"overdub","Clip-Loop auf 4 Takte":"clip_loop","Clip deaktivieren":"clip_off","Clip aktivieren":"clip_on",
            "MIDI-Loop verdoppeln":"double_loop","Noten legato":"edit_notes","Velocity auf 97":"edit_notes",
            "Humanize 20 Prozent":"edit_notes","Wahrscheinlichkeit 75 %":"edit_notes","Notenlänge 150 Prozent":"edit_notes",
            "MIDI einfangen":"capture","Aufnahmequantisierung auf 1/16":"record_quantize","Neue Szene":"create_scene",
            "Dupliziere Szene 3":"duplicate_scene","Zurück zum Arrangement":"back_to_arrangement","Starte ab Takt 17":"play"]
        for (t,op) in cases { XCTAssertEqual(p.parse(t)?.first?["op"] as? String, op, t) }
    }
    func testArguments() {
        XCTAssertEqual(p.parse("Setz einen Marker Refrain bei Takt 33")?.first?["name"] as? String,"Refrain")
        XCTAssertEqual(p.parse("Clip 3 Halbtöne tiefer")?.first?["number"] as? Int,-3)
        XCTAssertEqual(p.parse("Quantisiere den Clip auf 1/8T mit 75 %")?.first?["number"] as? Int,75)
        XCTAssertEqual(p.parse("Benenne Spur Bass in Sub Bass um")?.first?["name"] as? String,"Sub Bass")
        XCTAssertEqual(p.parse("Erstelle einen MIDI-Clip auf Bass ab Takt 9 für 4 Takte")?.first?["at_bar"] as? Int,9)
    }
    func testUnsafe() {
        for t in ["Dupliziere Spur Pad","Velocity 128","Humanize 101 Prozent","Lade Utility auf Pad","Färbe Spur Bass rot und starte Aufnahme","Clip aktivieren?","Dupliziere Szene 0","Erstelle eine Audiospur namens Test und starte Aufnahme"] { XCTAssertNil(p.parse(t),t) }
    }
    func testGuide() {
        let parser = Parser(state:["tracks":[["name":"Bass","id":"0"],["name":"Kick","id":"1"]],"selected_track":"0"])
        for t in [
            "Leg mir zwei MIDI-Spuren und eine Audiospur an",
            "Erstelle eine Return-Spur",
            "Erstelle eine MIDI-Spur namens Bass",
            "Wähle die Spur Bass aus",
            "Dupliziere Spur Bass",
            "Benenne Spur Bass in Sub Bass um",
            "Färbe Spur Bass blau",
            "Färbe Clip rot",
            "Bass stumm",
            "Bass nicht mehr stumm",
            "Solo Bass",
            "Bass Solo aus",
            "Alle Solos aus",
            "Kick und Bass 2 dB leiser",
            "Bass 1,5 dB lauter",
            "Bass auf minus 6 dB",
            "Bass 20 links",
            "Bass 30 rechts",
            "Bass mittig",
            "Bass scharf",
            "Bass unscharf",
            "Starte die Aufnahme",
            "Stopp",
            "Punch von Takt 9 bis 12 ein",
            "Prüfe die Pegel",
            "Monitoring Bass auto",
            "Neue Take-Lane für Bass",
            "Overdub an",
            "Overdub aus",
            "MIDI einfangen",
            "Aufnahmequantisierung auf 1/16",
            "Aufnahmequantisierung aus",
            "Play",
            "Stopp",
            "Rückgängig",
            "Wiederherstellen",
            "Metronom an",
            "Metronom aus",
            "Tempo auf 126",
            "Taktart auf 3/4",
            "Geh zu Takt 33",
            "Loop Takt 9 bis 16",
            "Loop an",
            "Loop aus",
            "Setz einen Marker",
            "Nächster Marker",
            "Vorheriger Marker",
            "Setz einen Marker Refrain bei Takt 33",
            "Starte ab Takt 17",
            "Neue Szene",
            "Erstelle eine Szene namens Intro",
            "Dupliziere Szene 3",
            "Starte Szene 3",
            "Stoppe alle Clips",
            "Zurück zum Arrangement",
            "Arrangement",
            "Dupliziere den Clip",
            "Kopier den Clip auf Takt 33",
            "Verschieb den Clip auf Takt 9",
            "Benenne den Clip in Strophe 1 um",
            "Lösch den Clip",
            "Erstelle einen MIDI-Clip auf Bass ab Takt 9 für 4 Takte",
            "Teile den Clip bei Takt 5",
            "Clip aktivieren",
            "Clip deaktivieren",
            "Clip 2 Halbtöne hoch",
            "Clip 3 Halbtöne tiefer",
            "Clip-Gain auf minus 3 dB",
            "Warp an",
            "Warp aus",
            "Clip-Loop an",
            "Clip-Loop aus",
            "Clip-Loop auf 4 Takte",
            "Quantisiere den Clip auf 1/16 mit 80 Prozent",
            "Velocity auf 97",
            "Notenlänge 150 Prozent",
            "Noten legato",
            "Humanize 20 Prozent",
            "Wahrscheinlichkeit 75 Prozent",
            "MIDI-Loop verdoppeln",
            "Lade EQ Eight auf Bass",
            "Setz einen Compressor auf den Bass",
            "Utility auf Bass aus",
            "Utility auf Bass an",
            "Nächstes Preset",
            "Session",
            "Arrangement",
            "Browser an",
            "Mixer aus",
            "Sends an",
            "Returns aus",
            "Clip-Ansicht an",
            "Geräte-Ansicht an",
            "Detailansicht aus",
            "Übersicht an",
            "Vollbild",
            "Reinzoomen",
            "Rauszoomen",
            "Spuren schmaler",
            "Spuren in normaler Breite",
            "Alle Gruppen einklappen",
            "Alle Gruppen ausklappen"
        ] { XCTAssertNotNil(parser.parse(t),t) }
    }
    func testState() {
        let st: JSON = ["tracks":[["id":"1","name":"Bass","devices":["Utility"]] as JSON],"selected_track":"1","tempo":128]
        XCTAssertEqual(Assistant.reportState("Welches Tempo?", st),"128 BPM")
        XCTAssertEqual(Assistant.reportState("Spurliste", st),"Bass")
        XCTAssertEqual(Assistant.reportState("Geräteliste", st),"Bass → Utility")
    }
}

final class MixedTests: XCTestCase {
    let st: JSON = ["tracks":[["name":"Bass","id":"0"],["name":"Kick","id":"1"]]]
    func testMixed() {
        let p = Parser(state:st)
        for t in ["Mute die Kick","Turn den Bass zwei dB down","Load EQ Eight auf Bass","Lade Utility on the Bass","Erstelle einen MIDI-Track namens Lead","Quantize den Clip auf 1/16","Create two Audiospuren","Velocity to 90"] {
            XCTAssertNotNil(p.parse(t),t)
        }
    }
    func testChoice() {
        XCTAssertEqual(Dictation.choices(["Bass zwei dB leiser","Turn the Bass down two dB"],state:st).count,1)
        XCTAssertEqual(Dictation.choices(["Mute Bass","Mute Kick"],state:st).count,2)
        XCTAssertEqual(Dictation.choices(["Play","Stop"],state:st).count,2)
        XCTAssertEqual(Dictation.choices(["",""],state:st).count,0)
    }
}
