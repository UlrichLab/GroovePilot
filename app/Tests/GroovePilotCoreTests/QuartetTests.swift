import XCTest
@testable import GroovePilotCore

final class QuartetTests: XCTestCase {
    let st: JSON = ["tempo": 100, "signature": "4/4", "tracks": [JSON](), "scenes": [], "bar": 1]
    private func names(_ l: [String]) -> JSON { var s = st; s["tracks"] = l.enumerated().map { ["id": "\($0.offset + 1)", "name": $0.element, "kind": "midi", "clips": [JSON]()] as JSON }; return s }

    func testSentences() {
        let p = Parser(state: st)
        for s in ["Schreib ein Quartett für Violine und Cello", "Schreib etwas für ein Quartett von Violine und Cello", "Erstelle ein Quartett mit Violine und Cello", "Ich möchte etwas für ein Streichquartett", "Schreib ein Quartett in G-Moll", "Ich wollte etwas für ein Quartett von Violine und Cello",
                  "Erstelle 4 Spuren für ein Streichquartett mit Violine und Cello", "Erstelle ein Stück für Violine I, Violine II, Viola und Cello", "Komponiere etwas für Streichquartett in D-Moll", "Mach mir ein komplexes Quartett-Arrangement für Streicher", "Write a string quartet in D minor", "Write something for a quartet of violin and cello"] {
            let w = Muse.read(s, p); XCTAssertEqual(w?.kind, "ensemble", s); XCTAssertEqual(w?.ensemble, 3, s); XCTAssertEqual(w?.instruments ?? ["?"], [String](), s)
        }
        XCTAssertNil(Muse.read("Schreib ein Quartett für Saxofon", p)); XCTAssertNil(Muse.read("Lösch das Quartett", p))
        XCTAssertNil(Muse.read("Schreib ein Quartett für Flöte, Oboe, Klarinette und Fagott", p)?.ensemble); XCTAssertEqual(Muse.read("Schreib etwas für Violine und Cello in D-Moll", p)?.instruments.count, 2)
    }

    /// Four lines that differ in rhythm and direction, inside their ranges, on the harmony, without hollow parallels.
    func testLines() throws {
        let m = Muse(); var same = [Double](), hollow = 0, steps = 0, block = 0, bars = 0, off = 0, strong = 0, worst = 0.0, crossed = 0, checked = 0
        for turn in 0..<4 { for key in 0..<12 { for scale in ["minor", "major"] { for (meter, bar) in [("4/4", 4.0), ("3/4", 3.0)] {
            var w = MusicWish(); w.kind = "ensemble"; w.ensemble = 3; w.key = key; w.scale = scale; var s = st; s["signature"] = meter
            let r = try m.compose(w, s, turn: turn), v = r.parts.map(\.notes); XCTAssertEqual(v.count, 4); XCTAssertEqual(r.bars, 16)
            for (p, n) in zip(r.parts, v) {
                XCTAssertGreaterThan(n.count, 24); XCTAssertTrue(n.allSatisfy { $0.p >= p.instrument.low && $0.p <= p.instrument.high && $0.len > 0.05 && $0.at >= 0 && $0.at + $0.len <= 16 * bar + 0.01 }, "\(p.name) \(key) \(scale)")
                XCTAssertTrue(zip(n, n.dropFirst()).allSatisfy { $0.at + $0.len <= $1.at + 0.01 }, "überlappt: \(p.name)")
            }
            for a in 0..<4 { for b in a + 1..<4 {
                let x = Set(v[a].map { Int($0.at * 100) }), y = Set(v[b].map { Int($0.at * 100) }), j = Double(x.intersection(y).count) / Double(x.union(y).count); same.append(j); worst = max(worst, j)
                func at(_ k: Int, _ t: Double) -> Int? { v[k].last { $0.at <= t + 0.01 && $0.at + $0.len > t }?.p }
                for t in x.intersection(y).sorted().map({ Double($0) / 100 }) where t > 0.9 {
                    guard let p = at(a, t), let q = at(b, t), let p0 = v[a].last(where: { $0.at < t - 0.01 })?.p, let q0 = v[b].last(where: { $0.at < t - 0.01 })?.p, p != p0, q != q0 else { continue }
                    steps += 1; if (p - q) % 12 == (p0 - q0) % 12, [0, 7, -5].contains((p - q) % 12) { hollow += 1 }
                }
                if b == a + 1 { for t in stride(from: 0.0, to: 16 * bar, by: 1) { if let p = at(a, t), let q = at(b, t) { checked += 1; if p < q { crossed += 1 } } } }
            } }
            for b in 0..<15 { bars += 1; let on = v.map { l in l.filter { $0.at >= Double(b) * bar - 0.01 && $0.at < Double(b + 1) * bar - 0.01 }.map { Int(($0.at - Double(b) * bar) * 100) } }; if Set(on).count < 3 { block += 1 } }
        } } } }
        print("QUARTETT gleicher Rhythmus im Mittel \(same.reduce(0, +) / Double(same.count)), höchstens \(worst); hohle Parallelen \(hollow)/\(steps); Blocktakte \(block)/\(bars); gekreuzt \(crossed)/\(checked)", off, strong)
        XCTAssertLessThan(same.reduce(0, +) / Double(same.count), 0.5); XCTAssertLessThan(Double(hollow) / Double(steps), 0.05); XCTAssertLessThan(Double(block) / Double(bars), 0.12); XCTAssertLessThan(Double(crossed) / Double(checked), 0.12)
    }
    func testVariantsAndPiece() throws {
        XCTAssertEqual(Chord(root: 9, tones: [0, 4, 7, 10], kind: "7", bass: 1).label(true), "A7/C#")
        let m = Muse(); var w = MusicWish(); w.kind = "ensemble"; w.ensemble = 3; w.key = 2; w.scale = "minor"
        let a = try m.compose(w, st, turn: 0), b = try m.compose(w, st, turn: 1)
        for k in 0..<4 { XCTAssertNotEqual(a.parts[k].notes, b.parts[k].notes) }
        XCTAssertEqual(a.parts[3].notes.last!.p % 12, 2)  // ends on the tonic
        for n in [2, 4, 5, 8, 12, 24] { w.bars = n; XCTAssertEqual(try m.compose(w, st, turn: 0).bars, n) }
        w.bars = nil; w.whole = true
        let p = try m.arrange(w, st, turn: 0); for c in 0..<6 { let on = p.parts.map { Set($0.clips[c].notes.map { Int($0.at * 100) }) }; XCTAssertGreaterThan(Set(on).count, 2, "Teil \(c)") }
    }
    func testExistingTracks() throws {
        let m = Muse(); var filled = false
        m.ask = { q in
            if q["cmd"] as? String == "state" { return ["ok": true, "tracks": filled ? [["id": "2", "clips": [["bar": 1, "end_bar": 5]]]] : []] }
            return q["cmd"] as? String == "run" ? ["ok": false, "needs_confirmation": true, "error": "Wirklich?"] : ["ok": true, "finds": []]
        }
        let s = names(["Drums", "Violine I", "Violine II", "Viola", "Cello"]); let free = try m.answer("Schreib ein Quartett für Violine und Cello", s, Parser(state: s))!, ops = free.pending!["actions"] as! [JSON]
        XCTAssertFalse(ops.contains { $0["op"] as? String == "create_track" }); XCTAssertEqual(ops.compactMap { ($0["tracks"] as? [String])?.first }, ["2", "3", "4", "5"])
        filled = true
        let full = try m.answer("Schreib ein Quartett für Violine und Cello", s, Parser(state: s))!, o = full.pending!["actions"] as! [JSON]
        XCTAssertEqual(o[0]["op"] as? String, "clear_range"); XCTAssertEqual(o[0]["bars"] as? Int, 16); XCTAssertEqual(o[0]["tracks"] as? [String], ["2"]); XCTAssertEqual(full.pending!["confirmed"] as? String, "Wirklich?"); XCTAssertTrue(full.text.contains("ersetzen?") || full.text.contains("Replace"))
    }
}
