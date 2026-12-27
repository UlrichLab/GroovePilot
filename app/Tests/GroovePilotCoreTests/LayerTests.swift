import XCTest
@testable import GroovePilotCore

/// The layers before the AI, and what the AI is given.
final class LayerTests: XCTestCase {
    let st: JSON = ["tracks": ["Kick", "Snare", "Bass", "Lead Vocal"].enumerated().map { ["id": "\($0)", "name": $1] as JSON }]
    func same(_ a: [JSON]?, _ b: [JSON]?, line: UInt = #line) { XCTAssertEqual(a as NSArray?, b as NSArray?, line: line) }

    func testLearnsForOtherTracksAndNumbers() {
        let h = Habits(file: nil)
        h.learn("Mach den Bass etwas leiser", [["op": "volume", "tracks": ["2"], "change_db": -1.5]], st)
        same(h.actions(for: "Mach die Snare etwas leiser", st), [["op": "volume", "tracks": ["1"], "change_db": -1.5]])
        XCTAssertNil(h.actions(for: "Mach die Snare deutlich leiser", st))
        h.learn("Zieh den Bass mal 3 dB nach unten", [["op": "volume", "tracks": ["2"], "change_db": -3]], st)
        same(h.actions(for: "Zieh die Kick mal 5 dB nach unten", st), [["op": "volume", "tracks": ["0"], "change_db": -5]])
    }
    func testOtherWordsForATrackOnlyInTheSameSet() {
        let h = Habits(file: nil)
        h.learn("Mach den Gesang stumm", [["op": "mute", "tracks": ["3"]]], st)
        same(h.actions(for: "Mach den Gesang stumm", st), [["op": "mute", "tracks": ["3"]]])
        XCTAssertNil(h.actions(for: "Mach den Gesang stumm", ["tracks": [["id": "3", "name": "Pad"] as JSON]]))
    }
    func testDoesNotKeepWhatDependsOnMore() {
        let h = Habits(file: nil)
        for (s, a) in [("Mach ihn etwas leiser", ["op": "volume", "tracks": ["2"], "change_db": -1.5]), ("Lösch die Clips vom Bass", ["op": "delete_clip", "tracks": ["2"]]),
                       ("Nimm den Bass auf", ["op": "record"]), ("Schreib eine Bassline auf Bass", ["op": "write_notes", "tracks": ["2"]])] as [(String, JSON)] {
            h.learn(s, [a], st); XCTAssertNil(h.actions(for: s, st), s)
        }
    }
    func testUndoForgets() {
        let h = Habits(file: nil)
        h.learn("Mach den Bass etwas leiser", [["op": "volume", "tracks": ["2"], "change_db": -1.5]], st)
        h.forgetNewest()
        XCTAssertNil(h.actions(for: "Mach den Bass etwas leiser", st))
    }
    func testEveryTopicFindsItsLines() {
        let lines = Brain.system.components(separatedBy: "\n")
        for t in Context.topics { for l in t.lines { XCTAssertTrue(lines.contains { $0.hasPrefix(l) }, "\(t.name): \(l)") } }
        for t in Context.topics { XCTAssertNotNil(try? NSRegularExpression(pattern: t.words), t.name) }
        XCTAssertLessThan(Context.instructions([], plugins: true).count, Brain.system.count / 2)
    }
    func testPlugins() {
        let all = ["Digitakt II", "Pro-Q 3", "Serum", "Valhalla VintageVerb", "Kontakt 8"] + (1...300).map { "Other \($0)" }
        XCTAssertEqual(Context.plugins(all, for: "leg das digitakt 2 an").first, "Digitakt II")
        XCTAssertEqual(Context.plugins(all, for: "lade valhalla vintage verb").first, "Valhalla VintageVerb")
        XCTAssertLessThan(Context.plugins(all, for: "mach die vocals wärmer").count, 21)
    }
}
