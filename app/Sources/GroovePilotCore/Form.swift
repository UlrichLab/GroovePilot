import Foundation

/// How a style tells its melody and builds a whole piece.
enum Family: String { case pop, club, hiphop, jazz, blues, rock, latin, art, calm }

struct Section { let de: String, en: String, id: String, bars: Int, energy: Int, players: String, chords: Int; var label: String { L(de, en) } }

enum Form {
    private static let families: [Family: Set<String>] = [
        .club: ["house", "deephouse", "techhouse", "prog", "melodictechno", "futurehouse", "frenchhouse", "edm", "techno", "acid", "hardtechno", "trance", "psytrance", "hardstyle", "disco", "garage", "breakbeat", "electro", "dnb", "jungle", "chicago", "soulfulhouse", "tropical", "basshouse", "slaphouse", "lofihouse", "microhouse", "electrohouse", "detroit", "dubtechno", "minimaltechno", "peaktime", "industrial", "schranz", "hardgroove", "ebm", "eurodance", "italo", "nudisco", "vocaltrance", "progtrance", "goa", "darkpsy", "gabber", "happyhardcore", "frenchcore", "breakcore", "bigbeat", "liquid", "neurofunk", "jumpup", "halftimednb", "brostep", "riddim", "melodicdubstep", "grime", "bassline", "speedgarage", "futuregarage", "footwork", "jersey", "baile", "gqom", "moombahton", "trapedm", "hyperpop", "glitchhop", "electroclash", "dubstep", "futurebass", "idm", "afrohouse", "amapiano"],
        .hiphop: ["triphop", "lofi", "boombap", "trap", "drill", "phonk", "rnb", "neosoul"], .jazz: ["jazz", "bebop", "jazzballad", "modaljazz", "gypsyjazz", "jazzwaltz", "fusion", "dixieland", "ragtime", "bossa", "fivefour"],
        .blues: ["blues", "rocknroll"], .rock: ["rock", "hardrock", "metal", "deathmetal", "punk", "grunge", "postrock"], .latin: ["samba", "salsa", "chacha", "tango", "reggaeton", "dancehall", "reggae", "dub", "ska", "afrobeat", "afrobeats", "funk"],
        .art: ["waltz", "march", "polka", "baroque", "classical", "romantic", "renaissance", "minimalism", "cinematic", "epic", "horror"], .calm: ["ambient", "impressionism", "indian", "eastasian", "arabic", "darkambient", "psychill", "vaporwave", "chillwave"]]
    static func family(_ id: String?) -> Family { id.flatMap { id in families.first { $0.value.contains(id) }?.key } ?? .pop }

    /// What a style plays in the mode its own progressions do not cover: neo soul in minor stays neo soul.
    static func other(_ style: Style, minor: Bool) -> [String] {
        let soul = ["gospel", "soul", "motown", "neosoul", "rnb", "liquid", "soulfulhouse", "frenchhouse", "vaporwave", "lofi", "chillwave", "futurebass", "deephouse", "lofihouse", "futuregarage"]
        let own: [String: ([String], [String])] = [  // minor, major
            "gospel": (["spiritual", "neo4", "minorturn", "worksong"], []), "reggae": (["reggaem", "dubvamp"], []), "ska": (["reggaem", "minorpop"], []), "dub": ([], ["reggae"]), "afrobeats": (["afro", "twochord"], []), "samba": (["bossam", "minorturn"], []),
            "afrobeat": ([], ["highlife", "funk"]), "afrohouse": ([], ["highlife", "slowjam"]), "amapiano": ([], ["slowjam", "neo2"]), "tango": ([], ["cad64", "bridge2"]), "metal": ([], ["heroic"]), "waltz": (["classicm", "deceptivem", "neapol"], []), "march": (["classicm", "picardy"], []),
            "ragtime": (["minorturn", "dimchain"], []), "bigbeat": (["funkm", "rock"], [])]
        if let o = own[style.id] { let l = minor ? o.0 : o.1; if !l.isEmpty { return l } }
        if soul.contains(style.id) { return minor ? ["neo4", "rnbdark", "minorturn", "rnbfall", "boomjazz", "twochord"] : ["neosoul", "slowjam", "rnb90", "neo2", "quietstorm", "soulclimb"] }
        switch family(style.id) {
        case .jazz: return minor ? ["251m", "minorturn", "autumn", "bossam", "circlem"] : ["251", "1625", "circle", "ladybird", "tritonesub"]
        case .blues: return minor ? ["minorblues"] : ["blues12", "blues12q"]
        case .hiphop: return minor ? ["boomjazz", "twochord", "rnbflat", "lofim"] : ["slowjam", "lofi", "rnb90"]
        case .latin: return minor ? ["salsa", "bossam", "reggaeton"] : ["montuno", "bossa", "three"]
        case .club: return minor ? ["epic", "trance", "house", "rnbflat"] : ["royalroad", "axisvi", "sensitive", "slowjam"]
        case .rock: return minor ? ["rock", "minorpop", "epic2"] : ["mixo", "grunge", "axis", "punk"]
        case .art: return minor ? ["classicm", "neapol", "circlem", "deceptivem", "german6", "chromlament"] : ["classic", "deceptive", "cad64", "prinner", "octaverule", "chorale"]
        case .calm: return minor ? ["cinematic", "twochord", "minor4"] : ["ambient", "lydian", "romantic"]
        default: return minor ? ["epic", "minorpop", "minor4", "relative"] : ["axis", "three", "doowop", "soulclimb"]
        }
    }

    /// players: d drums, b bass, c chords, m melody, p pad, r riser roll. energy 0 still … 3 full.
    static func sections(_ f: Family) -> [Section] {
        func s(_ de: String, _ en: String, _ id: String, _ bars: Int, _ e: Int, _ p: String, _ c: Int = 0) -> Section { Section(de: de, en: en, id: id, bars: bars, energy: e, players: p, chords: c) }
        let intro = "Intro", outro = "Outro"
        switch f {
        case .club: return [s(intro, intro, "in", 8, 1, "d"), s("Groove", "Groove", "a", 8, 2, "db"), s("Break", "Break", "b", 8, 0, "cpm"), s("Build-up", "Build-up", "up", 8, 1, "cpr"), s("Drop", "Drop", "c", 16, 3, "dbcmp"),
                             s("Break 2", "Break 2", "b", 8, 0, "cpm", 1), s("Build-up 2", "Build-up 2", "up", 8, 1, "cpr"), s("Drop 2", "Drop 2", "c", 16, 3, "dbcmp"), s(outro, outro, "out", 8, 1, "db")]
        case .hiphop: return [s(intro, intro, "in", 4, 0, "cp"), s("Hook", "Hook", "c", 8, 3, "dbcmp"), s("Strophe 1", "Verse 1", "a", 16, 2, "dbc"), s("Hook 2", "Hook 2", "c", 8, 3, "dbcmp"), s("Strophe 2", "Verse 2", "a", 16, 2, "dbcp"), s("Hook 3", "Hook 3", "c", 8, 3, "dbcmp"), s(outro, outro, "out", 4, 0, "cp")]
        case .jazz: return [s("Thema", "Head", "a", 16, 2, "dbcm"), s("Solo 1", "Solo 1", "solo", 16, 2, "dbcm"), s("Solo 2", "Solo 2", "solo2", 16, 3, "dbcm"), s("Thema 2", "Head 2", "a", 16, 2, "dbcm"), s("Schluss", "Ending", "end", 4, 1, "dbcm")]
        case .blues: return [s("Thema", "Head", "a", 12, 2, "dbcm"), s("Solo", "Solo", "solo", 12, 3, "dbcmp"), s("Break", "Break", "b", 12, 1, "dbc"), s("Thema 2", "Head 2", "a", 12, 3, "dbcmp")]
        case .art: return [s("Thema", "Theme", "a", 8, 1, "cm"), s("Thema 2", "Theme 2", "a", 8, 2, "bcmp"), s("Mittelteil", "Middle", "b", 8, 1, "bcm", 1), s("Steigerung", "Rise", "up", 8, 2, "dbcp"), s("Höhepunkt", "Climax", "c", 8, 3, "dbcmp"), s("Schluss", "Ending", "end", 4, 0, "bcmp")]
        case .calm: return [s("Teil A", "Part A", "a", 16, 0, "cp"), s("Teil B", "Part B", "b", 16, 1, "bcmp", 1), s("Teil A 2", "Part A 2", "c", 16, 1, "bcmp"), s("Schluss", "Ending", "end", 8, 0, "cp")]
        default:
            return [s(intro, intro, "in", 4, 1, f == .rock ? "dbc" : "cp"), s("Strophe 1", "Verse 1", "a", 8, 1, "dbcm"), s("Pre-Chorus", "Pre-chorus", "pre", 4, 2, "dbcp"), s("Refrain 1", "Chorus 1", "c", 8, 3, "dbcmp", 1), s("Strophe 2", "Verse 2", "a", 8, 2, "dbcm"), s("Pre-Chorus 2", "Pre-chorus 2", "pre", 4, 2, "dbcp"),
                    s("Refrain 2", "Chorus 2", "c", 8, 3, "dbcmp", 1), s("Bridge", "Bridge", "b", 8, 1, "bcmp", 2), s("Refrain 3", "Chorus 3", "c", 8, 3, "dbcmp", 1), s(outro, outro, "end", 4, 1, "bcp")]
        }
    }
    /// The form squeezed or stretched to a wanted length.
    static func fitted(_ list: [Section], _ bars: Int?) -> [Section] {
        guard let bars else { return list }
        var l = list
        while l.reduce(0, { $0 + $1.bars }) > bars, l.count > 3 { l.remove(at: l.count - 2) }
        let rest = bars - l.reduce(0) { $0 + $1.bars }, k = l.firstIndex { $0.energy == 3 } ?? l.count / 2
        if rest != 0, l[k].bars + rest > 0 { let x = l[k]; l[k] = Section(de: x.de, en: x.en, id: x.id, bars: x.bars + rest, energy: x.energy, players: x.players, chords: x.chords) }
        return l
    }

    /// Other patterns that work in the same place; "another version" and every section choose among them.
    static let beatChoice: [String: [String]] = ["house": ["house", "deep", "house2"], "techno": ["techno", "techno2", "techno3"], "trance": ["trance", "house2"], "trap": ["trap", "trap2", "trap3"], "drill": ["drill", "drill2"], "boombap": ["boombap", "boombap2", "boombap3"], "lofi": ["lofi", "boombap2"], "dnb": ["dnb", "dnb2", "dnb3"], "jungle": ["jungle", "dnb2"],
        "rock": ["rock", "rock2", "rock3"], "pop": ["pop", "pop2", "rock2"], "funk": ["funk", "funk2", "funk3"], "disco": ["disco", "disco2"], "garage": ["garage", "garage2"], "swing": ["swing", "swing2"], "metal": ["metal", "metal2"], "dembow": ["dembow", "dembow2"], "dubstep": ["dubstep", "dubstep2"], "salsa": ["salsa", "salsa2"], "breaks": ["breaks", "funk2"], "shuffle": ["shuffle", "shuffle2"],
        "onedrop": ["onedrop", "steppers"], "afrobeat": ["afrobeat", "afrobeat2"], "epic": ["epic", "epic2"], "halftime": ["halftime", "pop2"], "bossa": ["bossa", "bossa2"]]
    static let bassChoice: [String: [String]] = ["neuro": ["neuro", "dnb2"], "riddim": ["riddim", "wobble"], "hoover": ["hoover", "offbeat"], "donk": ["donk", "offbeat"], "offbeat": ["offbeat", "tech", "deep", "house"], "roll": ["roll", "psy", "pump"], "tech": ["tech", "house", "offbeat"], "deep": ["deep", "house"], "eighth": ["eighth", "drive", "push"], "funk": ["funk", "funk2", "funk3"], "808": ["808", "8082", "trap"], "trap": ["trap", "8082", "808"], "dnb": ["dnb", "dnb2"], "octave": ["octave", "octave2"], "two": ["two", "two2"], "boogie": ["boogie", "boogie2"],
        "reggae": ["reggae", "reggae2"], "tumbao": ["tumbao", "tumbao2"], "dembow": ["dembow", "drive"], "soul": ["soul", "motown", "funk3"], "acid": ["acid", "acid2"], "gallop": ["gallop", "chug"], "ballad": ["ballad", "two2"], "afro": ["afro", "funk3"], "log": ["log", "log2"], "boom": ["boom", "soul"], "drill": ["drill", "8082"], "wobble": ["wobble", "808"], "ukg": ["ukg", "deep"], "baroque": ["baroque", "baroque2"]]
    static let compChoice: [String: [String]] = ["piano": ["piano", "stab", "offbeat"], "stab": ["stab", "stab2", "piano"], "deep": ["deep", "stab2"], "quarter": ["quarter", "strum", "eighth"], "funk": ["funk", "funk2"], "half": ["half", "lofi"], "lofi": ["lofi", "half", "deep"], "skank": ["skank"], "gate": ["gate", "gate2"], "strum": ["strum", "strum2"], "power": ["power", "eighth", "chug"], "chug": ["chug", "chug2"], "montuno": ["montuno", "montuno2"], "hold": ["hold", "half"],
        "alberti": ["alberti", "broken"], "updown": ["updown", "broken"], "offbeat": ["offbeat", "stab"], "up": ["up", "pluck"], "pluck": ["pluck", "up"], "stride": ["stride"], "bossa": ["bossa", "bossa2"]]
    static let compsPerBar: [String: [String]] = ["charleston": ["x----x------", "..x-....x---", "x-......x---", "..x-......x-", "x----x---x--"], "comp": ["x----x--x---", "..x--x......", "x-....x..x--", "..x-....x-x-"]]

    /// Scale for the tune where players use fewer or other notes than the chords do.
    static func tune(_ style: String?, _ key: Key) -> Key {
        guard let style else { return key }
        var k = key
        if ["blues", "rocknroll"].contains(style) { k.scale = Theory.scale("minorblues") }
        else if family(style) == .rock, key.minor { k.scale = Theory.scale("minorpentatonic") }
        else if ["country", "bluegrass", "gospel", "soul", "motown", "rock", "punk", "afrobeats"].contains(style), !key.minor { k.scale = Theory.scale("majorpentatonic") }
        else if ["trap", "phonk", "rnb"].contains(style), key.minor, key.scale.id == "minor" { k.scale = Theory.scale("minorpentatonic") }
        return k
    }
}

extension Composer {
    /// The root in a register that suits the instrument, used by the walking line.
    private func floor(_ pc: Int, _ i: Instrument, near: Int) -> Int { (i.from...min(i.high, i.from + 21)).filter { $0 % 12 == pc }.min { abs($0 - near) < abs($1 - near) } ?? i.from + 5 }

    /// Quarter notes that go somewhere: root on the change, chord and scale tones on the way, a half step or fifth into the next root.
    mutating func walking(_ i: Instrument) -> [Note] {
        let list = spans
        var out = [Note](), last = i.from + 8, up = true
        for (k, s) in list.enumerated() {
            let n = Int(s.len.rounded()), next = list[(k + 1) % list.count].chord
            let scale = Theory.local(key, s.chord), tones = Set(s.chord.pcs)
            var p = floor(s.chord.low, i, near: last)
            if k > 0, list[k - 1].chord == s.chord, dice.chance(0.6), let t = s.chord.third { p = floor(t, i, near: last) }  // second bar of a chord starts elsewhere
            for b in 0..<max(1, n) {
                if b > 0 {
                    let goal = floor(next.low, i, near: last)
                    if b == n - 1 {
                        p = dice.pick([goal - 1, goal + 1, goal - 1, goal + 2, goal + 7])
                        if p < i.from || abs(p - last) > 9 || p == last { p = last == goal + 1 ? goal - 1 : goal + 1 }
                    } else {
                        if last > i.from + 17 { up = false } else if last < i.from + 5 { up = true } else if dice.chance(0.25) { up.toggle() }
                        let way = (1...5).map { last + (up ? $0 : -$0) }.filter { $0 >= i.low && scale.contains($0 % 12) }
                        p = (b % 2 == 0 ? way.first { tones.contains($0 % 12) } : nil) ?? way.first ?? last + 2
                    }
                }
                out.append(Note(p: p, at: s.at + Double(b), len: 0.9, vel: (b % 2 == 1 ? 98 : 90) + Double.random(in: -4...4, using: &dice)))
                if dice.chance(0.12), b < n - 1 { out.append(Note(p: p, at: s.at + Double(b) + 0.5, len: 0.3, vel: 58)) }  // skipped note
                last = p
            }
        }
        return fit(out, i)
    }

    /// An inner voice that lives: suspensions resolve downwards, gaps are filled with passing notes, repeated notes get a neighbour,
    /// and it moves mostly while the melody holds.
    mutating func living(_ v: Int, _ set: [[Int]], _ i: Instrument, against melody: [Note], playing: String? = nil) -> [Note] {
        let plain = line(v, set, i, playing: "") // one note for each chord, in the range of the instrument
        guard playing == nil else { return articulate(plain, playing) }
        let list = spans
        var out = [Note]()
        for k in list.indices {
            let s = list[k], p = plain[k].p, next = k + 1 < plain.count ? plain[k + 1].p : p, before = k > 0 ? plain[k - 1].p : p
            let scale = Theory.local(key, s.chord)
            func quiet(_ t: Double) -> Bool { !melody.contains { abs($0.at - t) < 0.05 } }
            var start = s.at
            // 4-3 and 7-6: keep the old note over the change, then resolve by step
            if k > 0, s.len >= 3, [1, 2].contains(before - p), key.pcs.contains(before % 12), !s.chord.pcs.contains(before % 12), dice.chance(0.6) {
                out.append(Note(p: before, at: s.at, len: 0.98, vel: 80)); start += 1
            }
            let end = s.at + s.len
            var fill = [Int]()
            if s.len >= 2, k + 1 < plain.count {
                let d = next - p
                if abs(d) >= 3, abs(d) <= 7 { fill = Array((min(p, next) + 1..<max(p, next)).filter { scale.contains($0 % 12) }.suffix(3)); if d < 0 { fill = Array((next + 1..<p).filter { scale.contains($0 % 12) }.reversed().suffix(3)) } }
                else if d == 0 { let near = [p + 1, p + 2, p - 1, p - 2].filter { scale.contains($0 % 12) }; if !near.isEmpty { fill = [dice.pick(near)]; if quiet(end - 1), s.len >= 4 { fill = [p] + fill; fill.removeFirst(); fill = [fill[0]] } } }
            }
            let step = fill.count == 3 ? 0.5 : 1.0, run = Double(fill.count) * step
            if fill.isEmpty || run > end - start - 1 || !(quiet(end - step) || dice.chance(0.5)) { out.append(Note(p: p, at: start, len: end - start - 0.04, vel: 74)); continue }
            out.append(Note(p: p, at: start, len: end - run - start, vel: 74))
            for (n, q) in fill.enumerated() { out.append(Note(p: q, at: end - run + Double(n) * step, len: step * 0.96, vel: 72)) }
        }
        return fit(out, i)
    }

    /// Short repeated figure on the notes of the chord, the engine under a rise or climax.
    func ostinato(_ i: Instrument, _ set: [[Int]], voice v: Int) -> [Note] {
        let plain = line(v, set, i, playing: ""), shape = [0, 0, 1, 0, 2, 0, 1, 0]
        return fit(zip(spans, plain).flatMap { s, n -> [Note] in
            let pcs = s.chord.pcs, up = (n.p + 1...n.p + 12).filter { pcs.contains($0 % 12) }, tones = [n.p] + up
            return (0..<Int((s.len / 0.5).rounded())).map { k in Note(p: tones[shape[k % 8] % tones.count], at: s.at + Double(k) * 0.5, len: 0.26, vel: k % 4 == 0 ? 92 : 72) }
        }, i)
    }

    /// Chord hits of the brass: long on the change, an answer near the end of the bar.
    func calls(_ v: Int, _ set: [[Int]], _ i: Instrument) -> [Note] {
        let plain = line(v, set, i, playing: "")
        return zip(spans, plain).flatMap { s, n -> [Note] in s.len < 3 ? [n] : [Note(p: n.p, at: s.at, len: s.len - 1.6, vel: 92), Note(p: n.p, at: s.at + s.len - 1.5, len: 0.4, vel: 84), Note(p: n.p, at: s.at + s.len - 1, len: 0.9, vel: 90)] }
    }

    /// A 303 line: one bar of sixteenths from the scale with rests, accents, octave jumps and slides (a slide overlaps the next note),
    /// repeated, with small changes in every fourth bar.
    mutating func acid(_ i: Instrument) -> [Note] {
        struct Step { var on: Bool, degree: Int, up: Int, accent: Bool, slide: Bool }
        func roll(_ d: inout Dice, _ k: Int) -> Step {
            Step(on: k == 0 || d.chance(0.72), degree: k == 0 ? 0 : d.pick([0, 0, 0, 0, 1, 2, 2, 4, 4, 6]), up: d.pick([0, 0, 0, 12, 12, -12]) * (k == 0 ? 0 : 1), accent: d.chance(0.35), slide: d.chance(0.28))
        }
        var pattern = [Step](); for k in 0..<16 { pattern.append(roll(&dice, k)) }
        var out = [Note]()
        for b in 0..<bars {
            var p = pattern
            if b % 4 == 3 { for k in 12..<16 { p[k] = roll(&dice, k) } }
            for k in 0..<16 where p[k].on {
                let t = Double(b) * bar + Double(k) * 0.25, c = chord(at: t), scale = Theory.local(key, c)
                let root = (i.from..<i.from + 12).first { $0 % 12 == c.low }!, ladder = (root..<root + 12).filter { scale.contains($0 % 12) }
                let n = ladder[p[k].degree % ladder.count] + p[k].up
                out.append(Note(p: n, at: t, len: p[k].slide ? 0.29 : 0.14, vel: p[k].accent ? 118 : 82))
            }
        }
        return fit(out, i)
    }

    /// Snare roll that gets denser and louder over the last bars before a drop.
    func riser() -> [(sound: String, note: Note)] {
        var out = [(sound: String, note: Note)]()
        let total = Double(bars) * bar, from = max(0, total - bar * 8)
        var t = from
        while t < total - 0.01 {
            let x = (t - from) / (total - from), step = x < 0.5 ? 1.0 : x < 0.75 ? 0.5 : 0.25
            if !(x > 0.97) { out.append(("snare", Note(p: 38, at: t, len: 0.2, vel: 48 + x * 70))) }
            t += step
        }
        return out
    }
}
