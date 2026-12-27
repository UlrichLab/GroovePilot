import XCTest
@testable import GroovePilotCore

final class LoopSongTests: XCTestCase {
    private let st: JSON = ["signature": "4/4", "tempo": 120.0, "loop": ["on": false, "bar": 1, "bars": 4] as JSON, "fingerprint": "x", "locators": [JSON]()]
    private func track(_ id: Int, _ name: String, _ scenes: [Int: Double] = [:], _ clips: [(Double, Double)] = []) -> JSON {
        ["id": "\(id)", "name": name, "drums": false, "clips": clips.map { ["name": "c", "bar": $0.0, "end_bar": $0.1] as JSON }, "slots": scenes.map { ["scene": $0.key, "name": "s", "playing": false, "warp": true, "bars": $0.value] as JSON }]
    }
    private var band: [JSON] { ["Kick", "Hats", "Clap", "Bass", "Chords", "Pad", "Lead"].enumerated().map { track($0.offset, $0.element, [1: $0.element == "Pad" ? 8 : 4]) } }

    func testSentences() {
        func w(_ s: String, _ ok: (LoopWish) -> Bool) { guard let x = LoopSong.read(s) else { return XCTFail("nicht erkannt: \(s)") }; XCTAssertTrue(ok(x), "\(s) → \(x)") }
        for s in ["Mach aus dem Loop ein Arrangement", "Bau aus meinem Loop einen Song", "Mach aus dem Loop einen ganzen Track", "Arrangiere den Loop", "Unterteil den Loop in Songteile", "Teile den Loop in einzelne Songteile und bau daraus ein Arrangement",
                  "Kannst du aus dem Loop ein Arrangement bauen?", "Turn the loop into a song", "Make an arrangement out of the loop", "Arrange my loop"] { w(s) { $0.style == nil && $0.parts.isEmpty && $0.scene == nil } }
        w("Mach aus Szene 2 ein Arrangement") { $0.scene == 2 }
        w("Mach aus dem Loop ein Techno-Arrangement mit 128 Takten") { $0.style == "techno" && $0.length == 128 }
        w("Arrangiere den Loop als House ab Takt 33") { $0.style == "house" && $0.at == 33 }
        w("Mach aus Takt 1 bis 8 einen Song") { $0.bar == 1 && $0.bars == 8 }
        w("Teile den Loop in Intro, Aufbau, Drop, Break, Drop und Outro") { $0.parts == ["in", "up", "c", "b", "c", "out"] }
        w("Bau aus dem Loop Intro, Strophe, Refrain, Strophe, Refrain, Outro") { $0.parts == ["in", "a", "c", "a", "c", "out"] }
        w("Turn scene 1 into a song with intro, build up, drop and outro") { $0.scene == 1 && $0.parts == ["in", "up", "c", "out"] }
        w("Mach aus dem 8 Takte Loop ein Arrangement") { $0.length == nil }
        for s in ["Mach den Loop doppelt so lang", "Loop den Drop", "Loop Takt 9 bis 16", "Loop an", "Mach aus Kick und Snare eine Gruppe", "Erstelle einen Techno-Song in F-Moll", "Mach einen House-Loop mit 8 Takten", "Starte Szene 2", "Teile den Clip bei Takt 5",
                  "Kopier die Szene Intro ins Arrangement ab Takt 90", "Mach den Drop lauter", "Mach aus dem Loop ein Arrangement und lösch den Bass", "Mach aus dem Loop kein Arrangement", "Wie mache ich aus dem Loop ein Arrangement?", "Schreib einen Loop mit Intro"] { XCTAssertNil(LoopSong.read(s), s) }
    }

    func testRoles() {
        for (n, r) in [("Kick", .kick), ("909 BD", .kick), ("Bassdrum", .kick), ("Hi-Hats", .drums), ("Clap 2", .drums), ("Percussion", .drums), ("Sub Bass", .bass), ("Reese", .bass), ("Warm Pad", .pad), ("Strings", .pad), ("Klavier", .chords), ("Synth Lead", .melody), ("Vocals", .melody), ("Riser", .other)] as [(String, LoopSong.Role)] {
            XCTAssertEqual(LoopSong.role(name: n, clip: "", drums: false, pitch: nil, voices: nil), r, n)
        }
        XCTAssertEqual(LoopSong.role(name: "1-MIDI", clip: "", drums: true, pitch: 40, voices: 2), .drums); XCTAssertEqual(LoopSong.role(name: "2-MIDI", clip: "", drums: false, pitch: 40, voices: 1), .bass)
        XCTAssertEqual(LoopSong.role(name: "3-MIDI", clip: "", drums: false, pitch: 60, voices: 3), .chords); XCTAssertEqual(LoopSong.role(name: "4-MIDI", clip: "", drums: false, pitch: 72, voices: 1), .melody); XCTAssertEqual(LoopSong.role(name: "Audio", clip: "Kick loop", drums: false, pitch: nil, voices: nil), .kick)
    }

    /// Every family, many sets of tracks and lengths: no holes, nothing lost, spans inside their section.
    func testPlans() {
        let sets: [[LoopSong.Role]] = [[.kick, .bass], [.kick, .drums, .drums, .bass, .chords, .pad, .melody], [.chords, .melody], [.other, .other, .other], [.kick, .drums], [.bass, .pad, .other], [.drums, .bass, .melody]]
        for style in [nil, "techno", "trap", "jazz", "blues", "rock", "salsa", "waltz", "ambient", "pop"] as [String?] { for roles in sets { for unit in [4, 3, 6] { for length in [nil, 16, 32, 64, 97, 128, 256] as [Int?] {
            var w = LoopWish(); w.style = style; w.length = length
            let list = LoopSong.sections(w, unit: unit), e = roles.enumerated().map { LoopSong.Element(id: "\($0.offset)", name: "\($0.element)", role: $0.element) }, plan = LoopSong.plan(list, e), what = "\(style ?? "-") \(roles) \(unit) \(length ?? 0)"
            let total = list.reduce(0) { $0 + $1.bars }
            if let length { XCTAssertLessThanOrEqual(abs(total - length), unit, what) }
            XCTAssertTrue(list.allSatisfy { $0.bars > 0 && $0.bars % unit == 0 }, what)
            var bar = 0
            for p in plan {
                XCTAssertEqual(p.bar, bar, what); bar += p.section.bars
                XCTAssertTrue(p.play.contains { $0.span.from == 0 }, "\(what) stumm: \(p.section.id)"); XCTAssertEqual(Set(p.play.map(\.element.id)).count, p.play.count, what)
                for x in p.play { XCTAssertTrue(x.span.from >= 0 && x.span.bars > 0 && x.span.from + x.span.bars <= p.section.bars, "\(what) \(p.section.id) \(x)") }
            }
            XCTAssertEqual(Set(plan.flatMap { $0.play.map(\.element.id) }).count, e.count, what)
        } } } }
    }

    func testLengths() {
        var w = LoopWish(); w.length = 128; w.style = "techno"
        XCTAssertTrue(LoopSong.sections(w, unit: 4).allSatisfy { $0.bars % 8 == 0 }); XCTAssertEqual(LoopSong.sections(w, unit: 4).reduce(0) { $0 + $1.bars }, 128)
    }

    func testProposal() throws {
        let now = Language.current; Language.current = "de-DE"; defer { Language.current = now }
        let a = try LoopSong.propose(LoopWish(), st, band), acts = a.pending?["actions"] as? [JSON] ?? []
        print("LOOPPLAN\n" + a.text)
        XCTAssertEqual(acts[0]["scene"] as? Int, 1); XCTAssertEqual(acts[0]["bars"] as? Int, 8); XCTAssertEqual(acts[0]["at_bar"] as? Int, 1); XCTAssertEqual(acts[0]["song_bars"] as? Int, 88)
        XCTAssertEqual(acts.filter { $0["op"] as? String == "set_marker" }.count, 9); XCTAssertTrue(a.text.hasSuffix("schreiben?")); XCTAssertTrue(a.text.contains("2:56"))
        // loop in the arrangement: everything, the brace, or named bars
        let arr = [track(1, "Kick", [:], [(1, 5)]), track(2, "Bass", [:], [(1, 5)])]
        XCTAssertEqual((try LoopSong.propose(LoopWish(), st, arr).pending?["actions"] as? [JSON])?[0]["at_bar"] as? Int, 5)
        var braced = st; braced["loop"] = ["on": true, "bar": 3, "bars": 2] as JSON
        XCTAssertEqual((try LoopSong.propose(LoopWish(), braced, arr).pending?["actions"] as? [JSON])?[0]["bar"] as? Int, 3)
        func fails(_ w: LoopWish, _ t: [JSON], _ want: String) { XCTAssertThrowsError(try LoopSong.propose(w, st, t)) { XCTAssertTrue($0.localizedDescription.contains(want), $0.localizedDescription) } }
        fails(LoopWish(), [track(1, "Kick", [1: 4])], "nur eine Spur"); fails(LoopWish(), [], "keine Clips"); fails(LoopWish(at: 2), arr, "Frei ist es ab Takt 5")
        fails(LoopWish(), [track(1, "Kick", [1: 4, 2: 4]), track(2, "Bass", [1: 4, 2: 4])], "Mehrere Szenen"); fails(LoopWish(scene: 7), band, "keine Clips")
    }
}
