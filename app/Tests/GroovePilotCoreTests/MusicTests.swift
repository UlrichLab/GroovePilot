import XCTest
@testable import GroovePilotCore

final class MusicTests: XCTestCase {
    let st: JSON = ["tracks": [["id": "0", "name": "Bass", "kind": "midi", "devices": ["Drift"]], ["id": "1", "name": "Lead Vocal", "kind": "audio"], ["id": "2", "name": "Drumkit", "kind": "midi", "devices": ["Kit"]], ["id": "3", "name": "Akkorde", "kind": "midi", "devices": [String]()], ["id": "M", "name": "Main"]] as [JSON],
                    "selected_track": "3", "tempo": 124, "signature": "4/4", "bar": 5, "fingerprint": "f", "scenes": [["n": 1], ["n": 2]] as [JSON]]
    lazy var p = Parser(state: st)
    func set(_ meter: String) -> JSON { st.merging(["signature": meter]) { $1 } }

    func testTables() {
        for s in Theory.scales { XCTAssertEqual(s.steps.first, 0); XCTAssertEqual(s.steps, Array(Set(s.steps)).sorted(), s.id); XCTAssertLessThan(s.steps.last!, 12) }
        func unique(_ x: [String], _ what: String) { let d = Dictionary(grouping: x) { $0 }.filter { $0.value.count > 1 }.keys; XCTAssertTrue(d.isEmpty, "\(what): \(d)") }
        unique(Theory.scales.map(\.id), "scale"); unique(Theory.scales.map { "\($0.steps)" }, "same steps"); unique(Theory.scales.flatMap(\.aliases), "scale names")
        unique(Styles.all.map(\.id), "style"); unique(Styles.all.flatMap(\.aliases), "style names"); unique(Orchestra.all.flatMap { Array(Set($0.aliases)) }, "instrument names"); unique(Styles.progressions.flatMap(\.aliases), "progression names")
        for p in Styles.progressions { for r in 0..<12 { for n in p.bars.flatMap({ $0 }) { XCTAssertNotNil(Theory.numeral(n, in: Key(root: r, scale: Theory.scale(p.minor ? "minor" : "major"), flats: false)), p.id + n) } } }
        for (n, b) in Styles.beats { for l in b.lines { XCTAssertTrue(Styles.kitNotes.contains { $0.0 == l.0 }, n + l.0); for x in l.1 { XCTAssertEqual(x.count, b.steps, "\(n) \(l.0)"); XCTAssertTrue(x.allSatisfy { ".xXo".contains($0) }) } } }
        for (n, b) in Styles.basses { XCTAssertTrue([16, 12, 3].contains(b.count), "bass \(n) \(b.count)") }
        for (n, c) in Styles.comps where !c.hasPrefix("arp") { XCTAssertTrue([16, 12, 3].contains(c.count), "comp \(n) \(c.count)") }
        for s in Styles.all {
            XCTAssertNotNil(Styles.basses[s.bass], s.id); XCTAssertNotNil(Styles.comps[s.comp], s.id); XCTAssertTrue(s.drums == "none" || Styles.beats[s.drums] != nil, s.id); XCTAssertTrue(Theory.scales.contains { $0.id == s.mode }, s.id)
            XCTAssertEqual(s.seats.count, 4); for x in s.seats { XCTAssertTrue(Orchestra.all.contains { $0.id == x }, s.id + x) }; for x in s.progressions { XCTAssertTrue(Styles.progressions.contains { $0.id == x }, s.id + x) }
        }
        for i in Orchestra.all { XCTAssertTrue(i.low <= i.from && i.from + 11 <= i.to + 1 && i.to <= i.high, i.id) }
        for e in Orchestra.ensembles { for s in e.seats { XCTAssertTrue(Orchestra.all.contains { $0.id == s.0 }, s.0) } }
        print("BESTAND", Theory.scales.count, "Skalen", Styles.progressions.count, "Folgen", Styles.all.count, "Stile", Orchestra.all.count, "Instrumente")
    }

    func testTheory() {
        func names(_ root: Int, _ s: String) -> String { let k = Theory.scale(s); return Theory.spelled(Key(root: root, scale: k, flats: Theory.flats(root, k))).joined(separator: " ") }
        XCTAssertEqual(names(6, "major"), "F# G# A# B C# D# E#"); XCTAssertEqual(names(3, "major"), "Eb F G Ab Bb C D"); XCTAssertEqual(names(2, "dorian"), "D E F G A B C"); XCTAssertEqual(names(9, "harmonicminor"), "A B C D E F G#")
        XCTAssertEqual(names(4, "phrygiandominant"), "E F G# A B C D"); XCTAssertEqual(names(0, "minorblues"), "C Eb F Gb G Bb")
        let am = Key(root: 9, scale: Theory.scale("minor"), flats: false), c = Key(root: 0, scale: Theory.scale("major"), flats: false)
        for (n, k, want) in [("VI", am, "F"), ("V7", am, "E7"), ("iiø", am, "Bm7b5"), ("bII", am, "A#"), ("vii°", am, "G#dim"), ("bVII", c, "A#"), ("V7/ii", c, "A7"), ("ii7", c, "Dm7"), ("Imaj7", c, "Cmaj7"), ("bII7", c, "C#7")] { XCTAssertEqual(Theory.numeral(n, in: k)?.label(false), want, n) }
        XCTAssertEqual((0..<7).map { Theory.stacked(am, $0).label(false) }, ["Am", "Bdim", "C", "Dm", "Em", "F", "G"])
        XCTAssertEqual(Theory.chord("F#m7/C#"), Chord(root: 6, tones: [0, 3, 7, 10], kind: "m7", bass: 1)); XCTAssertNil(Theory.chord("Hallo"))
        XCTAssertEqual(Theory.root("b", german: true)?.0, 10); XCTAssertEqual(Theory.root("b", german: false)?.0, 11); XCTAssertEqual(Theory.midi(60), "C3")
    }

    /// Everything the module can write, checked against the rules it claims to follow.
    func testEveryStyle() throws {
        let muse = Muse(); var pieces = 0
        for s in Styles.all { for (root, turn) in [(0, 0), (6, 1), (10, 2)] {
            var w = MusicWish(); w.kind = "band"; w.style = s.id; w.key = root; w.bars = 8
            let made = try muse.compose(w, set(s.meter), turn: turn); pieces += 1
            let bar = s.meter == "3/4" || s.meter == "6/8" ? 3.0 : s.meter == "5/4" ? 5 : s.meter == "7/8" ? 3.5 : 4
            XCTAssertGreaterThanOrEqual(made.parts.count, 2, s.id)
            for x in made.parts {
                XCTAssertFalse(x.notes.isEmpty, s.id + x.name)
                for n in x.notes {
                    XCTAssertTrue(x.instrument.low...x.instrument.high ~= n.p, "\(s.id) \(x.name) \(n.p)"); XCTAssertTrue(n.at >= 0 && n.at < bar * 8 && n.len > 0, "\(s.id) \(x.name) \(n)"); XCTAssertTrue(n.vel >= 1 && n.vel <= 127)
                }
                XCTAssertLessThan(x.notes.count, 4000)
            }

        } }
        XCTAssertEqual(pieces, Styles.all.count * 3)
    }

    func testEveryScaleInEveryKey() throws {
        let muse = Muse()
        for s in Theory.scales { for r in 0..<12 { for kind in ["chords", "melody", "bass", "scale"] {
            var w = MusicWish(); w.kind = kind; w.scale = s.id; w.key = r; w.bars = 4
            let made = try muse.compose(w, st, turn: 0)
            guard s.id != "minor", s.id != "harmonicminor", s.id != "major", !s.id.hasSuffix("blues"), kind != "bass" else { continue }
            let pcs = Set(s.steps.map { ($0 + r) % 12 })
            XCTAssertTrue(made.parts[0].notes.allSatisfy { pcs.contains($0.p % 12) }, "\(s.id) \(r) \(kind)")
        } } }
    }

    func testVoiceLeading() {
        var chords = 0, parallels = 0, leaps = 0, bad = [String]()
        for pr in Styles.progressions where pr.bars.allSatisfy({ $0.allSatisfy { !$0.hasSuffix("5") } }) { for r in [0, 4, 7, 10] {
            let key = Key(root: r, scale: Theory.scale(pr.minor ? "minor" : "major"), flats: false)
            let c = Composer(key: key, style: nil, bars: pr.bars.count, bar: 4, plan: pr.bars.map { $0.map { Theory.numeral($0, in: key)! } }, dice: Dice("t", 0)), v = c.voices(), ch = c.spans.map(\.chord)
            for i in v.indices {
                chords += 1
                XCTAssertTrue(v[i][0] >= v[i][1] && v[i][1] >= v[i][2] && v[i][2] >= v[i][3]); XCTAssertEqual(v[i][3] % 12, ch[i].low)
                if let t = ch[i].third { XCTAssertTrue(v[i].contains { $0 % 12 == t }) }
                guard i > 0 else { continue }
                for a in 0..<4 { if a < 3, abs(v[i][a] - v[i - 1][a]) > 7 { leaps += 1 }
                    for b in a + 1..<4 where v[i][a] != v[i - 1][a] && v[i][b] != v[i - 1][b] { let x = (v[i - 1][a] - v[i - 1][b]) % 12, y = (v[i][a] - v[i][b]) % 12; if x == y, x == 0 || x == 7 { parallels += 1; bad.append(pr.id) } } }
            }

        } }
        print("SATZ", chords, "Akkorde, Parallelen", parallels, Set(bad), "Sprünge", leaps)
        XCTAssertLessThan(Double(parallels) / Double(chords), 0.01)
    }

    func testMelody() {
        var steps = 0, moves = 0, onChord = 0, strong = 0
        for i in ["violin", "flute", "trumpet", "cello", "piccolo", "tuba", "horn"].map(Orchestra.get) { for d in ["l", "m", "h", "s", "x"] { for n in 0..<6 {
            let key = Key(root: n * 2, scale: Theory.scale("major"), flats: false)
            var c = Composer(key: key, style: nil, bars: 8, bar: 4, plan: Styles.progression("classic").bars.map { $0.map { Theory.numeral($0, in: key)! } }, dice: Dice(i.id + d, n))
            let m = c.melody(i, density: d)
            for (k, x) in m.enumerated() {
                if x.at.truncatingRemainder(dividingBy: 4) < 0.01 { strong += 1; if c.chord(at: x.at).pcs.contains(x.p % 12) { onChord += 1 } }
                XCTAssertTrue(i.from...i.to ~= x.p, "\(i.id) \(x.p)")
                if k > 0 { moves += 1; if abs(x.p - m[k - 1].p) <= 4 { steps += 1 }; XCTAssertLessThanOrEqual(abs(x.p - m[k - 1].p), 12) }
            }
            XCTAssertEqual(m.last!.p % 12, key.root)
        } } }
        XCTAssertEqual(strong, onChord); print("MELODIE", moves, "Schritte, davon klein", steps); XCTAssertGreaterThan(Double(steps) / Double(moves), 0.7)
    }

    func testWholePieces() throws {
        let muse = Muse(); var clips = 0, notes = 0, shapes = Set<String>()
        for s in Styles.all {
            var w = MusicWish(); w.kind = "band"; w.style = s.id; w.key = 2; w.whole = true
            let r = try muse.arrange(w, set(s.meter), turn: 0), bar = s.meter == "3/4" || s.meter == "6/8" ? 3.0 : s.meter == "5/4" ? 5 : s.meter == "7/8" ? 3.5 : 4
            XCTAssertGreaterThanOrEqual(r.bars, 44, s.id); XCTAssertGreaterThanOrEqual(r.marks.count, 4)
            for p in r.parts { for c in p.clips { clips += 1; notes += c.notes.count
                for n in c.notes { XCTAssertTrue(p.instrument.low...p.instrument.high ~= n.p && n.at >= 0 && n.at < Double(c.bars) * bar && n.vel <= 127, "\(s.id) \(p.name) \(c.name) \(n)") } }
                XCTAssertLessThanOrEqual(p.clips.map { $0.bar + $0.bars - 1 }.max()!, r.bars) }
            let mel = r.parts.first { $0.name == L("Melodie", "Melody") }?.clips ?? []
            shapes.formUnion(mel.map { "\($0.notes.map { [Double($0.p), $0.at] })" })
        }
        for e in Orchestra.ensembles.indices { for (key, scale) in [(0, "major"), (7, "minor")] {
            var w = MusicWish(); w.kind = "ensemble"; w.ensemble = e; w.key = key; w.scale = scale; w.whole = true
            let r = try muse.arrange(w, st, turn: 0); XCTAssertEqual(r.parts.count, Orchestra.ensembles[e].seats.count, Orchestra.ensembles[e].en); XCTAssertEqual(r.bars, 44)
            let tonic = Theory.numeral(scale == "major" ? "I" : "i", in: Key(root: key, scale: Theory.scale(scale), flats: false))!.pcs
            for p in r.parts { if let l = p.clips.last, l.name == L("Schluss", "Ending"), let n = l.notes.last { XCTAssertTrue(tonic.contains(n.p % 12), "\(p.name) endet auf \(n.p)") }
                for c in p.clips { for n in c.notes { XCTAssertTrue(p.instrument.low...p.instrument.high ~= n.p, "\(p.name) \(c.name) \(n)") } } }
        } }
        print("GANZE", clips, "Clips", notes, "Noten,", shapes.count, "verschiedene Melodien")
    }

    /// A style asked for in the other mode keeps chords of its own.
    func testOtherMode() throws {
        for s in Styles.all { for minor in [true, false] { for id in Form.other(s, minor: minor) { XCTAssertEqual(Styles.progression(id).id, id); XCTAssertEqual(Styles.progression(id).minor, minor, "\(s.id) \(id)") } } }
        for s in ["neosoul", "liquid", "bebop", "gospel"] { var w = MusicWish(); w.kind = "chords"; w.style = s; w.key = 5; w.scale = "minor"
            XCTAssertNotNil(try Muse().compose(w, st, turn: 0).note.range(of: "m7|m9|m11|C7", options: .regularExpression), s) }
    }

    func testLength() throws { let muse = Muse(); for n in [24, 32, 48, 64, 100] { var w = MusicWish(); w.kind = "band"; w.style = "house"; w.bars = n; XCTAssertEqual(try muse.arrange(w, st, turn: 0).bars, n) } }

    /// The outer voices of an ensemble: how often do tune and bass run in hollow parallels?
    func testOuterVoices() throws {
        var bad = 0, all = 0
        for r in 0..<12 { for turn in 0..<6 { for scale in ["minor", "major"] {
            var w = MusicWish(); w.kind = "ensemble"; w.ensemble = 3; w.key = r; w.scale = scale; w.bars = 8
            let p = try Muse().compose(w, st, turn: turn).parts, up = p[0].notes, low = p[3].notes
            for b in 1..<8 { let t = Double(b) * 4
                guard let x = up.first(where: { abs($0.at - t) < 0.01 }), let y = low.first(where: { abs($0.at - t) < 0.01 }), let a = up.last(where: { $0.at < t - 0.01 }), let c = low.last(where: { $0.at < t - 0.01 }), a.p != x.p, c.p != y.p else { continue }
                all += 1; if (a.p - c.p) % 12 == (x.p - y.p) % 12, [0, 7].contains((x.p - y.p) % 12) { bad += 1 } }
        } } }
        print("AUSSEN", bad, "von", all); XCTAssertLessThan(Double(bad) / Double(all), 0.04)
    }

    func testElements() throws {
        for (id, _) in [("stab", 1), ("lead", 1), ("acid", 1), ("counter", 1), ("roll", 1), ("arp", 1), ("bass", 1), ("chords", 1), ("melody", 1)] { for s in Styles.all where s.meter == "4/4" && Form.family(s.id) == .club {
            var w = MusicWish(); w.kind = id; w.style = s.id; w.key = 9; let a = try Muse().compose(w, st, turn: 0), b = try Muse().compose(w, st, turn: 1)
            XCTAssertFalse(a.parts[0].notes.isEmpty, s.id + id); if id != "roll" { XCTAssertNotEqual(a.parts[0].notes.map { [Double($0.p), $0.at] }, b.parts[0].notes.map { [Double($0.p), $0.at] }, "\(s.id) \(id): Variante gleich") }
        } }
        XCTAssertEqual(Theory.numeral("V^3", in: Key(root: 0, scale: Theory.scale("major"), flats: false))?.label(false), "G/B"); XCTAssertEqual(Theory.numeral("I^5", in: Key(root: 0, scale: Theory.scale("major"), flats: false))?.label(false), "C/G")
        XCTAssertEqual(Theory.numeral("Ger6", in: Key(root: 0, scale: Theory.scale("minor"), flats: true))?.root, 8); XCTAssertEqual(Theory.numeral("IV@1", in: Key(root: 0, scale: Theory.scale("major"), flats: false))?.label(false), "F/C")
    }

    func testSentences() throws {
        func w(_ s: String, line: UInt = #line, _ f: (MusicWish) -> Bool) { guard let x = Muse.read(s, p) else { return XCTFail("nicht erkannt: " + s, line: line) }; XCTAssertTrue(f(x), "\(s): \(x)", line: line) }
        w("Schreib eine Melodie in D-Dorisch für Flöte") { $0.kind == "melody" && $0.key == 2 && $0.scale == "dorian" && $0.instruments == ["flute"] }
        w("Mach mir 8 Takte Jazz-Akkorde in Es-Dur") { $0.kind == "chords" && $0.key == 3 && $0.style == "jazz" && $0.bars == 8 }
        w("Erstelle einen Techno-Beat") { $0.kind == "drums" && $0.style == "techno" }
        w("House Beat") { $0.kind == "drums" && $0.style == "house" }
        w("Schreib ein Streichquartett in G-Moll") { $0.kind == "ensemble" && $0.ensemble == 3 && $0.key == 7 && $0.scale == "minor" }
        w("Erstelle ein episches Orchesterstück in D-Moll, 16 Takte") { $0.kind == "ensemble" && $0.ensemble == 0 && $0.style == "epic" && $0.bars == 16 }
        w("Schreib einen Walking Bass in F-Dur") { $0.kind == "bass" && $0.key == 5 }
        w("Akkorde Am F C G auf Akkorde") { $0.kind == "chords" && $0.chords == ["Am", "F", "C", "G"] && $0.target == "3" }
        w("Schreib die Akkorde ii7 V7 Imaj7 in Bb-Dur") { $0.chords == ["ii7", "V7", "Imaj7"] && $0.key == 10 }
        w("Leg Spuren für alle Orchesterinstrumente an") { $0.kind == "tracks" && $0.instruments.count == Orchestra.everyone.count }
        w("Leg Spuren für Violine, Bratsche und Cello an") { $0.kind == "tracks" && $0.instruments.sorted() == ["cello", "viola", "violin"] }
        w("Schreib ein Stück für Violine, Cello und Klavier in A-Moll") { $0.kind == "band" || $0.kind == "ensemble" }
        w("Write a melody for trumpet in B minor") { $0.key == 11 && $0.scale == "minor" && $0.instruments == ["trumpet"] }
        w("Schreib eine Melodie in B-Moll") { $0.key == 10 }
        w("Create a trap beat") { $0.kind == "drums" && $0.style == "trap" }
        w("Mach eine Bassline dazu") { $0.kind == "bass" && $0.together }
        w("Schreib einen Drum and Bass Beat") { $0.kind == "drums" && $0.style == "dnb" }
        w("Erstelle einen Lo-Fi Song in F-Dur mit Kontakt") { $0.kind == "band" && $0.style == "lofi" && $0.kontakt }
        w("Erstelle ein Orchesterstück in C-Moll als MIDI-Datei") { $0.kind == "ensemble" && $0.file }
        w("Schreib die Tonleiter A harmonisch Moll") { $0.kind == "scale" && $0.key == 9 && $0.scale == "harmonicminor" }
        w("Schreib eine traurige Melodie für Cello ab Takt 9") { $0.scale == "minor" && $0.at == 9 && $0.instruments == ["cello"] }
        w("Mach eine Bossa Nova") { $0.kind == "band" && $0.style == "bossa" }
        w("Schreib einen 12-Takt-Blues in E") { $0.progression == "blues12" && $0.key == 4 }
        w("Make a string quartet in G minor") { $0.ensemble == 3 && $0.key == 7 }
        w("Schreib Akkorde für Gitarre im Flamenco-Stil") { $0.instruments == ["guitar"] && $0.style == "flamenco" }
        w("Schreib eine Bassline auf Bass in A-Moll") { $0.kind == "bass" && $0.target == "0" }
        w("Schreib einen Rock-Beat auf Drumkit") { $0.kind == "drums" && $0.target == "2" }
        w("Schreib Drums, Bass und Akkorde für House in A-Moll") { $0.kind == "band" && $0.instruments.sorted() == ["#bass", "#chords", "#drums"] }
        w("Schreib ein Stück für Klavier und Kontrabass im Jazz-Stil") { $0.style == "jazz" }
        for x in ["Schreib Gospel-Akkorde in As-Dur", "Schreib Gospel-Akkorde mit Durchgangsakkorden", "Schreib Akkorde in As-Dur"] { print("TEIL", x, Muse.read(x, p) != nil) }
        for (c, k) in [("Dm7 G7 Cmaj7 A7", "C-Dur"), ("Am F C G", "A-Moll"), ("Em Am D7 G", "G-Dur"), ("Fm Bbm C7 Fm", "F-Moll")] { let x = try Muse().compose(Muse.read("Schreib eine Akkordfolge mit " + c, p)!, ["signature": "4/4"], turn: 0); XCTAssertTrue(x.note.hasPrefix(k), "\(c): \(x.note)") }
        w("Schreib eine Acid-Line in A-Moll") { $0.kind == "acid" }
        w("Erstelle einen Drum-and-Bass-Song") { $0.kind == "band" && $0.style == "dnb" && $0.whole }
        w("Erstelle einen Techno-Song mit Intro und Aufbau in F-Moll") { $0.style == "techno" && $0.whole }
        w("Mach mir einen Snare-Roll für Trance") { $0.kind == "roll" && $0.style == "trance" }
        w("Schreib House-Stabs in C-Moll") { $0.kind == "stab" && $0.style == "house" }
        w("Schreib Hi-Hats für Trap") { $0.kind == "hats" && $0.style == "trap" }
        w("Schreib Gospel-Akkorde in As-Dur mit Durchgangsakkorden") { $0.kind == "chords" && $0.style == "gospel" && $0.key == 8 && $0.rich }
        w("Komponiere eine Sinfonie in C-Moll") { $0.kind == "ensemble" && $0.ensemble == 0 && $0.whole }
        w("Schreib einen Trugschluss in G-Dur") { $0.progression == "deceptive" && $0.key == 7 }
        w("Schreib Akkorde im Neo-Soul-Stil in Eb-Moll") { $0.style == "neosoul" && $0.key == 3 }
        w("Schreib Pizzicato-Streicher in C-Dur") { $0.playing == "pizzicato" }
        for s in ["Bass leiser", "Bass", "Flöte", "Mach den Bass wärmer", "Lade EQ Eight auf Bass", "Erstelle eine Spur namens Techno", "Lade eine warme Vocal-Chain auf Lead Vocal", "Mach das Schlagzeug druckvoller", "Schreib einen Songtext über Liebe", "Mach die Akkorde leiser",
                  "Wie klingt Techno?", "Mach den Beat schneller", "Schreib eine Melodie wie Hans", "Lösch die Melodie", "Schreib eine Bassline und mach den Bass leiser", "Akkorde", "Spiel ab dem Drop", "Mach den Bass", "Mute drums", "Spiel den Song", "Leg eine MIDI-Spur an", "Gruppiere Kick und Snare als Drums"] {
            if let x = Muse.read(s, p) { XCTFail("sollte nicht greifen: \(s): \(x)") }
        }
    }

    func testKnowledge() {
        let now = Language.current; Language.current = "de-DE"; defer { Language.current = now }
        XCTAssertEqual(Muse.knowledge("Welche Noten hat D-Dorisch?", st), "D Dorisch: D E F G A B C"); XCTAssertEqual(Muse.knowledge("Welche Akkorde gibt es in A-Moll?", st), "A-Moll: Am · Bdim · C · Dm · Em · F · G")
        for q in ["Welche Stile kennst du?", "Welche Skalen gibt es?", "Welche Instrumente kennst du?", "Tonumfang der Oboe", "Welche Akkordfolgen passen zu Jazz?", "What notes are in F# major?", "Welchen Tonumfang hat das Cello?"] { XCTAssertNotNil(Muse.knowledge(q, st), q) }
        for q in ["Welche Spuren sind stumm?", "Welche Tonart?", "Was ist auf dem Bass?", "Welche Noten liegen im Clip?"] { XCTAssertNil(Muse.knowledge(q, st), q) }
    }

    func testIntoLive() throws {
        let muse = Muse(); var runs = [JSON]()
        let lib = ["Violin Strings.adv", "Flute Basic.adv", "Reed Synth.adg", "Artist Series - Violin Articulation.vstpreset", "StrohViolin - The Stroh Violin.vstpreset", "707 Core Kit.adg", "Grand Piano.adg"]
        muse.ask = { r in
            if r["cmd"] as? String == "finds" { let q = (r["name"] as! String).lowercased().replacingOccurrences(of: " kontakt", with: ""); return ["finds": lib.filter { $0.lowercased().contains(q) }.map { [$0, "preset", $0.hasSuffix("vstpreset") ? "Kontakt Presets" : "", ""] }] }
            if r["cmd"] as? String == "state" { return ["tracks": [["id": "2", "name": "Drumkit", "devices": ["K"], "racks": [["pads": ["C1": "BD Hard", "D1": "Snare 1", "F#1": "Hat Closed"]]], "clips": [["bar": 1, "end_bar": 9]]] as JSON, ["id": "3", "devices": [String]()] as JSON]] }
            runs.append(r); return ["ok": true, "done": ["ok"]]
        }
        let a = try muse.answer("Schreib eine Melodie für Flöte in C-Dur", st, p)!; XCTAssertNil(a.pending)
        XCTAssertEqual((runs[0]["actions"] as! [JSON]).map { $0["op"] as! String }, ["create_track", "load_sound", "write_notes"]); XCTAssertEqual((runs[0]["actions"] as! [JSON])[2]["at_bar"] as? Int, 5)
        XCTAssertNotNil(try muse.answer("Schreib einen Rock-Beat auf Drumkit", st, p)!.pending)  // a clip is there already: ask first
        let o = try muse.answer("Schreib ein Streichquartett in G-Moll mit Kontakt", st, p)!; let l = o.pending!["actions"] as! [JSON]
        XCTAssertEqual(l.filter { $0["op"] as? String == "create_track" }.count, 4); XCTAssertEqual(l[1]["name"] as? String, "Artist Series - Violin Articulation")
        XCTAssertEqual(Set(l.compactMap { ($0["tracks"] as? [String])?.first }), ["N0", "N1", "N2", "N3"])
        muse.folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        _ = try muse.answer("Schreib ein Streichquartett in G-Moll als MIDI-Datei", st, p)
        let f = try FileManager.default.contentsOfDirectory(at: muse.folder, includingPropertiesForKeys: nil); XCTAssertEqual(f.count, 1); let d = try Data(contentsOf: f[0]); XCTAssertEqual(Array(d.prefix(14)), [77, 84, 104, 100, 0, 0, 0, 6, 0, 1, 0, 5, 1, 224]); try FileManager.default.removeItem(at: muse.folder)
    }

    func testKontaktNames() {
        let lib = ["Shapeshift - Violin Textures", "StrohViolin - The Stroh Violin", "Artist - Violin Articulation", "Trombones a2 - Falls", "Trombone Ensemble - Sustains", "Some Trumpets - Articulations", "Trumpet Licks", "Bass Clarinets Hits", "Solo Clarinet", "Horns Pro - Tuba", "Vintage - Alto Sax", "Chamber Evolutions - Basses Grid", "Strings - Dark Ensemble", "Solo Viola", "Cellos - Sustain legato", "Concert Grand - Open"]
        for (i, want) in [("violin", "Artist - Violin Articulation"), ("trombone", "Trombone Ensemble - Sustains"), ("trumpet", "Some Trumpets - Articulations"), ("clarinet", "Solo Clarinet"), ("tuba", "Horns Pro - Tuba"), ("altosax", "Vintage - Alto Sax"), ("doublebass", nil), ("horn", nil), ("viola", "Solo Viola"), ("cello", "Cellos - Sustain legato"), ("piano", "Concert Grand - Open"), ("bassclarinet", nil)] as [(String, String?)] { XCTAssertEqual(Kontakt.best(lib, Orchestra.get(i)), want, i) }
    }
}
