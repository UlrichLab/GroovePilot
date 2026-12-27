import XCTest
@testable import GroovePilotCore

final class HarmonyTests: XCTestCase {
    private let st: JSON = ["signature": "4/4", "tempo": 120.0, "tracks": [JSON](), "scenes": ["1", "2", "3"]]
    private func c(_ s: String) -> Chord { Theory.chord(s)! }
    private func notes(_ v: [Int]) -> String { v.map { Theory.note($0 % 12, flats: true) }.joined(separator: " ") }
    private func read(_ s: String) -> MusicWish? { Muse.read(s, Parser(state: st)) }

    func testKinds() {
        XCTAssertGreaterThan(Theory.kinds.count, 110)
        XCTAssertEqual(Set(Theory.kinds.map(\.0)).count, Theory.kinds.count)
        for k in Theory.kinds { XCTAssertEqual(Theory.chord("C" + k.0)?.tones, k.1, k.0); XCTAssertEqual(k.1.sorted(), k.1) }
        for (a, b) in [("CM7", "Cmaj7"), ("CΔ9", "Cmaj9"), ("C-7", "Cm7"), ("Cø", "Cm7b5"), ("C°7", "Cdim7"), ("C+", "Caug"), ("Cmin7", "Cm7"), ("C69", "C6/9"), ("C7(b9)", "C7b9"), ("Csus", "Csus4"), ("Cmaj", "C")] { XCTAssertEqual(c(a).tones, c(b).tones, a) }
        XCTAssertNil(Theory.chord("Chor")); XCTAssertNil(Theory.chord("Das")); XCTAssertNil(Theory.chord("Bass"))
        let k = Key(root: 0, scale: Theory.scale("major"), flats: false)
        for (n, l) in [("V7", "G7"), ("ii9", "Dm9"), ("V13", "G13"), ("#iv°7", "F#dim7"), ("V7alt", "G7alt"), ("V13b9", "G13b9"), ("iiø", "Dm7b5"), ("iii11", "Em11"), ("V9sus4", "G9sus4"), ("I6", "C6"), ("i6", "Cm6"), ("Imaj9", "Cmaj9")] { XCTAssertEqual(Theory.numeral(n, in: k)?.label(false), l) }
    }

    /// Every voicing of every chord holds only notes of the chord, its tensions or its bass, inside the range, without mud.
    func testEveryVoicing() {
        var made = 0
        for kind in Theory.kinds where kind.1.count > 2 { for root in 0..<12 {
            let c = Chord(root: root, tones: kind.1, kind: kind.0, bass: nil), scale = Set(Harmony.scale(c).steps.map { ($0 + root) % 12 })
            for s in Voicing.styles {
                for v in Voicing.options(c, s.id, scale: scale, 48...84) {
                    made += 1
                    XCTAssertEqual(v, v.sorted(), s.id); XCTAssertEqual(Set(v).count, v.count, "\(s.id) \(kind.0)"); XCTAssertTrue(v.first! >= 48 && v.last! <= 84)
                    if ["close", "open", "drop2", "drop3", "drop24", "block", "spread", "shell", "guide"].contains(s.id) { XCTAssertTrue(Set(v.map { $0 % 12 }).isSubset(of: Set(c.pcs)), "\(s.id) \(kind.0) \(v)") }
                    let third = c.third, guide = third.map { t in v.contains { $0 % 12 == t } } ?? true
                    if !["fourths", "slash", "upper"].contains(s.id) { XCTAssertTrue(guide, "\(s.id) \(c.label(true)) ohne Terz: \(notes(v))") }
                }
            }
        } }
        print("VOICINGS", made)
    }

    func testKnownVoicings() {
        func has(_ chord: String, _ style: String, _ want: String) {
            let x = c(chord), all = Voicing.options(x, style, scale: Set(Harmony.scale(x).steps.map { ($0 + x.root) % 12 }), 43...84).map(notes)
            XCTAssertTrue(all.contains(want), "\(chord) \(style): \(all.prefix(6))")
        }
        has("Dm7", "rootless", "F A C E"); has("Dm7", "rootless", "C E F A"); has("G7", "rootless", "F A B E"); has("G7", "rootless", "B E F A")
        has("Cmaj7", "drop2", "G C E B"); has("Cmaj7", "drop3", "E C G B"); has("Cmaj7", "open", "C G E B"); has("Dm7", "sowhat", "D G C F A")
        has("G7", "shell", "G B F"); has("G7", "upper", "G B F A Db E"); has("Cmaj7", "rootlessspread", "E B D G"); has("Bm7b5", "rootless", "D F A B"); has("G7b9", "rootless", "B Eb F Ab")
        has("C", "open", "C G E")
    }

    /// Led chords stay close: a II–V–I in every key moves by small steps.
    func testLeading() throws {
        for id in Voicing.styles.map(\.id) { var far = 0, moves = 0, worst = 0
            for key in 0..<12 {
                let k = Key(root: key, scale: Theory.scale("major"), flats: true), plan = ["ii7", "V7", "Imaj7", "vi7", "ii7", "V7", "Imaj7", "Imaj7"].map { [Theory.numeral($0, in: k)!] }
                var m = Composer(key: k, style: nil, bars: 8, bar: 4, plan: plan, dice: Dice("x", 0)); m.voicing = id
                let v = m.hands(Orchestra.get("piano"), bassBelow: true); XCTAssertEqual(v.count, 8)
                for (a, b) in zip(v, v.dropFirst()) { let d = abs(a.last! - b.last!); moves += 1; far += d > 5 ? 1 : 0; worst = max(worst, d) }
            }
            print("FÜHRUNG", id, "Sprünge über Quarte", far, "von", moves, "größter", worst)
            if !["upper", "block"].contains(id) { XCTAssertLessThan(Double(far) / Double(moves), 0.12, id) }
        }
        let k = Key(root: 0, scale: Theory.scale("major"), flats: false)
        var m = Composer(key: k, style: nil, bars: 3, bar: 4, plan: ["Dm7", "G7", "Cmaj7"].map { [c($0)] }, dice: Dice("x", 0)); m.voicing = "rootless"
        let v = m.hands(Orchestra.get("piano"), bassBelow: true).map(notes); XCTAssertTrue(["F A C E", "C E F A"].contains(v[0]), "\(v)"); print("II-V-I", v)
        let low = m.hands(Orchestra.get("piano"), bassBelow: false); XCTAssertEqual(low.map { $0[0] % 12 }, [2, 7, 0])
    }

    func testDetect() {
        for (n, want) in [([0, 4, 7], "C"), ([0, 4, 7, 11], "Cmaj7"), ([4, 7, 0], "C/E"), ([2, 5, 9, 0], "Dm7"), ([11, 2, 5, 9], "Bm7b5"), ([7, 11, 2, 5], "G7"), ([0, 4, 10], "C7"), ([0, 3, 6, 9], "Cdim7"), ([0, 5, 7], "Csus4"), ([4, 7, 11, 0], "Cmaj7/E"), ([7, 11, 5, 8], "G7b9")] {
            XCTAssertEqual(Harmony.detect(n).first?.label(true), want)
        }
        // every kind with a fifth is found again among the names of its own notes
        for k in Theory.kinds where k.1.count > 2 && !k.0.contains("no5") && k.0 != "alt7" { XCTAssertTrue(Harmony.detect(k.1.map { $0 % 12 }).contains { $0.root == 0 && Set($0.pcs) == Set(k.1.map { $0 % 12 }) }, k.0) }
    }

    func testQuestions() {
        let now = Language.current; Language.current = "de-DE"; defer { Language.current = now }
        func q(_ s: String, _ want: String...) { let a = Muse.knowledge(s, st); for w in want { XCTAssertTrue(a?.contains(w) == true, "\(s) → \(a ?? "nil")") } }
        q("Welche Voicings kennst du?", "15 Voicings", "Drop 2"); q("Zeig mir Voicings für Dm7", "Rootless", "So What", "Drop 3")
        q("Welcher Akkord ist C E G B?", "Cmaj7"); q("Welcher Akkord besteht aus D F A C", "Dm7", "F6")
        q("Welche Skalen passen zu G7?", "G Mixolydisch"); q("Welche Skalen passen zu E7 in C-Dur?", "E Phrygisch Dominant"); q("Welche Skala passt zu Dm7 in C-Dur?", "Dm7: D Dorisch"); q("Welche Skala passt zu G7alt?", "Alteriert")
        q("Was kann ich statt G7 spielen?", "Db7", "Dm7"); q("Welche Töne hat Cmaj7#11?", "C E G B F#"); q("Welche Spannungstöne hat Cm7?", "9 (D)", "11 (F)")
        q("Welche Akkorde kann ich in C-Dur ausleihen?", "Fm7", "Abmaj7"); q("Welche Akkorde hat C-Dur?", "Dm"); q("Welche Töne hat G Mixolydisch?", "G A B C D E F")
        for s in ["Welche Spuren sind stumm?", "Welche Noten sind im Clip?", "Zeig mir den Mixer", "Welche Effekte liegen auf dem Bass?", "Was macht der Compressor?"] { XCTAssertNil(Muse.knowledge(s, st), s) }
        Language.current = "en-US"
        XCTAssertTrue(Muse.knowledge("Which scales fit G7?", st)?.contains("Mixolydian") == true); XCTAssertTrue(Muse.knowledge("What chord is C E G B?", st)?.contains("Cmaj7") == true); XCTAssertTrue(Muse.knowledge("Show me voicings for Dm7", st)?.contains("Drop 2") == true)
    }

    func testSentences() {
        func w(_ s: String, _ ok: (MusicWish) -> Bool) { guard let x = read(s) else { return XCTFail("nicht erkannt: \(s)") }; XCTAssertTrue(ok(x), "\(s) → \(x)") }
        w("Schreib Dm7 G7 Cmaj7 in Drop 2") { $0.voicing == "drop2" && $0.chords.count == 3 && $0.kind == "chords" }
        w("Schreib Dm9 G13b9 Cmaj7#11 mit Drop-2-Voicings") { $0.voicing == "drop2" && $0.chords == ["Dm9", "G13b9", "Cmaj7#11"] }
        w("Schreib Neo-Soul-Akkorde in Eb-Moll mit Rootless Voicings") { $0.voicing == "rootless" && $0.style == "neosoul" && $0.key == 3 }
        w("Schreib Akkorde in C-Dur in weiter Lage") { $0.voicing == "spread" && $0.key == 0 }
        w("Schreib Akkorde in C-Dur mit offenen Voicings") { $0.voicing == "open" }
        w("Schreib Blockakkorde für Klavier in F-Dur") { $0.voicing == "block" && $0.kind == "chords" && $0.instruments == ["piano"] }
        w("Schreib Jazz-Akkorde in F-Dur mit Upper Structures") { $0.voicing == "upper" }
        w("Schreib Akkorde in D-Moll mit So-What-Voicings") { $0.voicing == "sowhat" }
        w("Schreib Quartakkorde in D-Moll") { $0.voicing == "fourths" }
        w("Schreib Shell Voicings in Bb-Dur") { $0.voicing == "shell" && $0.key == 10 }
        w("Schreib Gospel-Akkorde in Ab-Dur mit schönen Voicings") { $0.voicing == "auto" }
        w("Write chords in C minor with rootless voicings") { $0.voicing == "rootless" && $0.key == 0 }
        w("Write Dm7 G7 Cmaj7 in drop 2") { $0.voicing == "drop2" }
        w("Schreib ii7 V7alt Imaj9 in F-Dur in Drop 3") { $0.voicing == "drop3" && $0.chords.count == 3 }
        w("Schreib einen euklidischen Rhythmus 5 in 8") { $0.euclid == [5, 8] && $0.kind == "euclid" }
        w("Write a euclidean rhythm 3 in 8") { $0.euclid == [3, 8] }
        w("Schreib ein Trance-Arp in A-Moll aufwärts") { $0.order == "up" && $0.kind == "arp" }
        w("Schreib eine lange Kadenz in F") { $0.progression == "longcadence" }
        w("Schreib eine 2-5-1 in C-Dur") { $0.progression == read("Schreib eine 2 5 1 in C-Dur")?.progression && $0.progression != nil }
        for s in ["Öffne den Mixer", "Offene Hi-Hats leiser", "Geh zu Drop 2", "Mach Drop 2 lauter", "Schreib Drop", "Enge Spuren"] { XCTAssertNil(read(s)?.voicing, s) }
    }

    func testHonest() throws {
        let now = Language.current; Language.current = "de-DE"; defer { Language.current = now }
        func n(_ s: String) throws -> String { try Muse().compose(read(s)!, st, turn: 0).note }
        XCTAssertTrue(try n("Schreib C F G in C-Dur mit Rootless Voicings").contains("passt das Voicing nicht")); XCTAssertFalse(try n("Schreib Quartakkorde in D-Moll").contains("nicht"))
        XCTAssertTrue(try n("Schreib Quartakkorde in D-Moll").contains("Dm7")); XCTAssertTrue(try n("Schreib Jazz-Akkorde in F-Dur").contains("Voicing: Rootless")); XCTAssertFalse(try n("Schreib Akkorde in C-Dur").contains("Voicing"))
        XCTAssertTrue(try n("Schreib Jazz-Akkorde in F-Dur mit Upper Structures").contains("nur über Dominanten"))
    }

    func testEuclid() throws {
        var w = MusicWish(); w.kind = "euclid"; w.bars = 2
        for (k, n, want) in [(3, 8, 12), (5, 8, 20), (4, 16, 8), (7, 16, 14)] { w.euclid = [k, n]; let p = try Muse().compose(w, st, turn: 0).parts[0].notes; XCTAssertEqual(p.count, want); XCTAssertEqual(p[0].at, 0) }
    }

    func testVoicedPieces() throws {
        for s in Styles.all where s.meter == "4/4" { for v in Voicing.styles {
            var w = MusicWish(); w.kind = "chords"; w.style = s.id; w.key = 5; w.voicing = v.id
            let p = try Muse().compose(w, st, turn: 0).parts[0]; XCTAssertFalse(p.notes.isEmpty)
            for n in p.notes { XCTAssertTrue(p.instrument.low...p.instrument.high ~= n.p, "\(s.id) \(v.id) \(n.p)") }
        } }
    }
}
