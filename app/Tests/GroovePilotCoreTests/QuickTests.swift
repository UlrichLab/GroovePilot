import XCTest
@testable import GroovePilotCore

final class QuickTests: XCTestCase {
    let parser = Parser(state: [:])
    func testTracks() {
        for (text, kinds) in [
            ("Leg mir zwei MIDI-Spuren und eine Audiospur an", ["midi","midi","audio"]),
            ("Lege eine MIDI Spur an.", ["midi"]),
            ("Erstelle vier Audiospuren", Array(repeating: "audio", count: 4)),
            ("create a new MIDI track and two audio tracks", ["midi","audio","audio"]),
            ("Erzeuge eine Return-Spur", ["return"])] {
            let got = parser.parse(text)
            XCTAssertEqual(got?.compactMap { $0["kind"] as? String }, kinds, text)
            XCTAssertTrue(got?.allSatisfy { $0["op"] as? String == "create_track" } == true)
        }
    }
    func testIncomplete() {
        for t in ["Erstelle zwei MIDI-Spuren und lösche Bass", "Leg 0 Audiospuren an", "Erstelle 17 MIDI-Spuren", "Erstelle MIDI-Spuren", "Wie erstelle ich eine Audiospur?", "Erstelle eine MIDI-Spur mit Serum"] {
            XCTAssertNil(parser.parse(t), t)
        }
    }
    func testSecondProgram() throws {
        for s in [#"{"reply":"ok","actions":[{"op":"create_track","kind":"midi"}]}"#, #"{"reply":"","actions":[{"op":"volume","db":-3,"tracks":["1"]}]}"#] {
            _ = try Provider.decode(Data(s.utf8), schema: Brain.schema)
        }
        for s in [#"{"reply":"","actions":[{"op":"bad"}]}"#, #"{"reply":"","actions":[{"op":"volume","db":true}]}"#, "{}"] {
            XCTAssertThrowsError(try Provider.decode(Data(s.utf8), schema: Brain.schema))
        }
    }
    func testControl() {
        let k = Knowledge(topics: [], controls: ["Compressor": [.init(controls: ["Attack (1 ms)"], text: "Test", sure: false)]])
        XCTAssertTrue(k.exactControl("compressor attack")?.contains("Attack (1 ms)") == true)
        XCTAssertNil(k.exactControl("compressor"))
    }
    func testSearch() {
        XCTAssertEqual(Quick.query("PlugShelf: Clean Pop Vocal", prefix: "plugshelf:"), "Clean Pop Vocal")
        XCTAssertTrue(Assistant().ask("Wissen: EQ Eight").ok)
    }
}
