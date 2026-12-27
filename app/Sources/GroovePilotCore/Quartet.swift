import Foundation

/// String quartet: four players with lines of their own. The texture changes every four bars: theme over accompaniment, dialogue of the violins,
/// the cello sings, the viola sings, and staggered entries that lead into the cadence.
extension Composer {
    static let quartetSeats = ["violin1", "violin2", "viola", "cello"]

    /// Harmony in four-bar phrases: opening, answer, excursion to the relative key, cadence. Inversions give the cello a line.
    static func quartetPlan(minor: Bool, bars: Int, bar: Double, closing: Bool, turn: Int) -> [[String]] {
        let opening = minor ? [["i", "V7^3 i", "iv i^3", "iiø^3 V7"], ["i", "VI", "iv iiø^3", "V7"], ["i v^3", "iv^3 V", "i VI", "V7"]] : [["I", "V7^3 I", "IV I^3", "ii^3 V7"], ["I", "vi", "IV ii", "V7"], ["I V^3", "vi iii", "IV ii", "V7"]]
        let answer = minor ? [["i^3 iv", "VII7 III", "VI iiø^3", "V7"], ["i", "iv VII7", "III VI", "iiø^3 V7"]] : [["I^3 IV", "V7 I", "vi ii", "V7"], ["I", "IV V7", "iii vi", "ii^3 V7"]]
        let away = minor ? ["III", "VII7^3 III", "VI iv", "V7"] : ["vi", "III7^3 vi", "IV ii", "V7"]
        let end = minor ? ["i^3 iv", "VI iiø^3", "i^5 V7", "i"] : ["I^3 IV", "vi ii^3", "I^5 V7", "I"]
        let round = [opening[turn % 3], answer[turn % 2], away, answer[(turn + 1) % 2]]
        var out = [String]()
        while out.count < bars { out += round[(out.count / 4) % 4] }
        out = Array(out.prefix(bars))
        if closing { let n = min(4, bars); out.replaceSubrange(bars - n..<bars, with: end.suffix(n)) }
        return out.map { b in
            let c = b.split(separator: " ").map(String.init)
            return bar == 4 || c.count == 1 ? c : [c.first { $0.hasPrefix("V7") } ?? c[0]]  // two chords only fit an even bar
        }
    }

    mutating func quartet(_ who: [Instrument], density: String, lift: Int, section: Section?, final: Bool) -> [[Note]] {
        let set = voices(), list = spans, energy = section?.energy ?? 2
        let plain = (0..<4).map { line($0, set, who[$0], playing: "") }
        let theme = melody(who[0], density: density, lift: lift, against: plain[3])
        let held = (0..<4).map { v in v == 0 ? plain[0] : living(v, set, who[v], against: theme) }
        var out = [[Note]](repeating: [], count: 4)

        func between(_ n: [Note], _ a: Double, _ b: Double) -> [Note] {  // a held note that began earlier is taken up again
            n.compactMap { x in
                guard x.at < b - 0.01, x.at + x.len > a + 0.3 else { return nil }
                var x = x; let end = min(x.at + x.len, b); x.at = max(x.at, a); x.len = end - x.at; return x
            }
        }
        func below(_ k: Int, _ v: Int) -> [Int] {  // the voice's note and chord tones under it
            let p = plain[v][k].p, pcs = list[k].chord.pcs
            return [p] + (max(who[v].low, p - 12)..<p).reversed().filter { pcs.contains($0 % 12) }
        }
        func beside(_ p: Int, _ k: Int, up: Bool) -> Int {
            let s = Theory.local(key, list[k].chord)
            return (1...2).map { p + (up ? $0 : -$0) }.first { s.contains($0 % 12) } ?? p + (up ? 2 : -2)
        }
        func inside(_ a: Double, _ b: Double) -> [Int] { list.indices.filter { list[$0].at > a - 0.01 && list[$0].at < b - 0.01 } }

        // the cello or viola carries: root, another chord tone, a step into the next root
        func carrying(_ v: Int, _ a: Double, _ b: Double, _ d: inout Dice) -> [Note] {
            inside(a, b).flatMap { k -> [Note] in
                let s = list[k], p = plain[3][k].p + (v == 2 ? 12 : 0), next = (k + 1 < plain[3].count ? plain[3][k + 1].p : plain[3][k].p) + (v == 2 ? 12 : 0)
                func n(_ p: Int, _ at: Double, _ len: Double) -> Note { Note(p: p, at: s.at + at, len: len * 0.95, vel: at == 0 ? 80 : 72) }
                if k == list.count - 1 { return [n(p, 0, s.len)] }
                let tone = (max(who[v].low, p - 9)...p + 9).filter { $0 != p && s.chord.pcs.contains($0 % 12) }.min { abs($0 - (p + next) / 2) < abs($1 - (p + next) / 2) } ?? p
                let from = s.len >= 4 ? tone : p
                var step = beside(next, k, up: from > next); if step == from || step < who[v].low { step = beside(next, k, up: from <= next) }
                if s.len >= 4 { return d.pick([[n(p, 0, 2), n(tone, 2, 1), n(step, 3, 1)], [n(p, 0, 1.5), n(tone, 1.5, 0.5), n(p, 2, 1), n(step, 3, 1)], [n(p, 0, 3), n(step, 3, 1)]]) }
                if s.len >= 3 { return d.chance(0.5) ? [n(p, 0, 2), n(step, 2, 1)] : [n(p, 0, 1), n(tone, 1, 1), n(step, 2, 1)] }
                return s.len >= 2 && d.chance(0.6) ? [n(p, 0, 1), n(step, 1, 1)] : [n(p, 0, s.len)]
            }
        }
        // short bass notes with air between them
        func light(_ v: Int, _ a: Double, _ b: Double) -> [Note] {
            inside(a, b).flatMap { k -> [Note] in
                let s = list[k], t = below(k, v), p = plain[v][k].p
                return s.len >= 4 ? [Note(p: p, at: s.at, len: 0.9, vel: 76), Note(p: t.count > 1 ? t[1] : p, at: s.at + 2, len: 0.9, vel: 66)] : [Note(p: p, at: s.at, len: 0.9, vel: 74)]
            }
        }
        // broken chord in eighths that breathes on the beat
        func wave(_ v: Int, _ a: Double, _ b: Double, _ shape: [Int]) -> [Note] {
            inside(a, b).flatMap { k -> [Note] in
                let s = list[k], t = below(k, v)
                return (1..<max(2, Int(s.len * 2))).map { Note(p: t[shape[($0 - 1) % shape.count] % t.count], at: s.at + Double($0) / 2, len: 0.44, vel: $0 % 2 == 0 ? 64 : 58) }
            }
        }
        // notes tied over the beat; in the climax a measured tremolo
        func offbeat(_ v: Int, _ a: Double, _ b: Double) -> [Note] {
            inside(a, b).flatMap { k -> [Note] in
                let s = list[k], t = below(k, v)
                if energy == 3 { return (0..<Int(s.len * 4)).map { Note(p: t[$0 >= Int(s.len * 2) && t.count > 1 ? 1 : 0], at: s.at + Double($0) / 4, len: 0.23, vel: $0 % 4 == 0 ? 82 : 66) } }
                var out = [Note(p: t[0], at: s.at, len: 0.46, vel: 66)], at = 0.5
                while at < s.len - 0.01 { let l = min(1, s.len - at); out.append(Note(p: t[at >= s.len / 2 && s.len >= 3 && t.count > 1 ? 1 : 0], at: s.at + at, len: l * 0.94, vel: 68)); at += 1 }
                return out
            }
        }
        // answers above the singer: a rest, then a sigh onto the chord tone
        func sigh(_ v: Int, _ a: Double, _ b: Double) -> [Note] {
            inside(a, b).flatMap { k -> [Note] in
                let s = list[k], p = plain[v][k].p
                if s.len < 2 { return [Note(p: p, at: s.at, len: s.len * 0.95, vel: 66)] }
                let wait = s.len >= 3 ? 1.0 : 0.5, lean = s.len >= 3 ? 1.0 : 0.5
                return [Note(p: beside(p, k, up: true), at: s.at + wait, len: lean, vel: 74), Note(p: p, at: s.at + wait + lean, len: (s.len - wait - lean) * 0.92, vel: 64)]
            }
        }
        // a motif in another place and instrument: same rhythm and contour, notes of the harmony there
        func echo(_ src: [Note], to at: Double, _ v: Int) -> [Note] {
            guard let first = src.first else { return [] }
            let i = who[v], mean = src.reduce(0) { $0 + $1.p } / src.count, aim = v == 3 ? 57 : v == 2 ? 62 : (i.from + i.to) / 2
            let move = [-36, -24, -12, 0, 12].min { abs(mean + $0 - aim) < abs(mean + $1 - aim) }!
            let origin = (first.at / bar).rounded(.down) * bar
            var last: Int?, before = first.p
            return src.map { n in
                var x = n; x.at = n.at - origin + at
                let c = chord(at: x.at), beat = x.at.truncatingRemainder(dividingBy: bar), strong = beat < 0.01 || n.len >= 1.4 || bar == 4 && abs(beat - 2) < 0.01
                let ok = strong ? Set(c.pcs) : Theory.local(key, c), want = last.map { $0 + n.p - before } ?? n.p + move
                func price(_ p: Int) -> Int { abs(p - want) * 2 + abs(p - n.p - move) + (last == p && n.p != before ? 5 : 0) + (last.map { abs($0 - p) > 9 } == true ? 20 : 0) }
                x.p = (i.low...min(i.high, i.to + 7)).filter { ok.contains($0 % 12) }.min { price($0) < price($1) } ?? want
                last = x.p; before = n.p; return x
            }
        }

        let phrases = max(1, Int((Double(bars) / 4).rounded(.up)))
        let order: [Character] = switch section?.id ?? "" {
            case "b": ["C", "V"]
            case "up": ["F", "D"]
            case "c": ["T", "D"]
            case "end": ["F"]
            case "a" where energy >= 2: ["D", "V"]
            default: ["T", "D", "C", "V"]
        }
        let motif = theme.filter { $0.at < bar - 0.01 }
        for n in 0..<phrases {
            let a = Double(n * 4) * bar, b = min(Double(bars), Double(n * 4 + 4)) * bar, half = a + 2 * bar, whole = b - a > 3.9 * bar
            let last = n == phrases - 1
            let kind: Character = !whole ? "T" : last && (final || section == nil) ? "F" : order[(n + turn * (n > 0 ? 1 : 0)) % order.count]
            let song = theme.filter { $0.at > a - 0.6 && $0.at < b - 0.6 || last && $0.at >= a }, start = n == 0 ? theme.filter { $0.at < half - 0.01 } : theme.filter { $0.at < 2 * bar - 0.01 }
            let shape = dice.pick([[0, 1, 2, 1], [0, 2, 1, 2], [2, 1, 0, 1]])
            func put(_ v: Int, _ x: [Note]) { out[v] += x }
            switch kind {
            case "D":  // first violin asks, second answers
                put(0, theme.filter { $0.at >= a - 0.01 && $0.at < half - 0.01 }); put(0, sigh(0, half, b))
                put(1, between(held[1], a, half)); put(1, echo(theme.filter { $0.at >= a - 0.01 && $0.at < half - 0.01 }, to: half, 1))
                put(2, energy == 3 ? offbeat(2, a, b) : wave(2, a, b, shape)); put(3, light(3, a, b))
            case "C":  // cello sings, viola carries
                put(0, sigh(0, a, b)); put(1, offbeat(1, a, b)); put(2, carrying(2, a, half, &dice)); put(2, light(2, half, b).map { var x = $0; x.p = plain[2][inside(x.at - 2.1, x.at + 0.1).last ?? 0].p; return x })
                put(3, echo(start, to: a, 3)); put(3, echo(start, to: half, 3))
            case "V":  // viola sings first, then the first violin takes over
                put(0, sigh(0, a, half)); put(0, theme.filter { $0.at >= half - 0.01 && $0.at < b - 0.01 })
                put(1, wave(1, a, b, shape)); put(2, echo(start, to: a, 2)); put(2, offbeat(2, half, b)); put(3, carrying(3, a, b, &dice))
            case "F":  // entries one after the other, then all together into the cadence
                put(0, echo(motif, to: a, 0)); put(0, theme.filter { $0.at >= a + bar - 0.01 && $0.at < b - 0.01 })
                let gap = bar == 4 ? 2.0 : bar
                for v in 1...2 { let at = a + Double(v) * gap; put(v, echo(motif, to: at, v)); put(v, between(held[v], at + bar, b)) }
                if bar == 4 { put(3, echo(motif, to: a + 6, 3)); put(3, between(carrying(3, a, b, &dice), a + 10, b)) } else { put(3, carrying(3, a, b, &dice)) }
            default:  // theme with accompaniment
                put(0, song); put(3, carrying(3, a, b, &dice))
                if n % 2 == turn % 2 { put(1, wave(1, a, b, shape)); put(2, offbeat(2, a, b)) } else { put(1, offbeat(1, a, b)); put(2, wave(2, a, b, shape)) }
            }
        }
        return cleaned(out.enumerated().map { v, x in single(fit(x, who[v])) }, who)
    }

    /// Two voices moving from fifth to fifth or octave to octave melt into one. The less important of them takes another note of the harmony.
    private func cleaned(_ voices: [[Note]], _ who: [Instrument]) -> [[Note]] {
        var out = voices
        func hollow(_ v: Int, _ k: Int, _ p: Int) -> Int {  // how often note k of voice v would do that, coming and going
            guard out[v].indices.contains(k) else { return 0 }
            var bad = 0
            for (from, to) in [(k - 1, k), (k, k + 1)] where from >= 0 && to < out[v].count {
                let x = from == k ? p : out[v][from].p, y = to == k ? p : out[v][to].p, t = out[v][to].at
                if x == y { continue }
                for o in 0..<4 where o != v {
                    guard let j = index(out[o], t), abs(out[o][j].at - t) < 0.01, j > 0, out[o][j].p != out[o][j - 1].p else { continue }
                    let a = (x - out[o][j - 1].p) % 12, b = (y - out[o][j].p) % 12
                    // the lower voice sees the same interval from the other side
                    let gone = [((a + 12) % 12, (b + 12) % 12), ((12 - a) % 12, (12 - b) % 12)][v < o ? 0 : 1]
                    if gone.0 == gone.1, gone.0 == 0 || gone.0 == 7 { bad += 1 }
                }
            }
            return bad
        }
        func index(_ l: [Note], _ t: Double) -> Int? {  // the last note that began by then
            var a = 0, b = l.count
            while a < b { let m = (a + b) / 2; if l[m].at <= t + 0.01 { a = m + 1 } else { b = m } }
            return a > 0 ? a - 1 : nil
        }
        func sounding(_ v: Int, _ t: Double) -> Int? { out.indices.contains(v) ? index(out[v], t).map { out[v][$0] }.flatMap { $0.at + $0.len > t ? $0.p : nil } : nil }
        for _ in 0..<3 {
            for v in [2, 1, 3, 0] { for k in out[v].indices {
                let n = out[v][k], now = hollow(v, k, n.p)
                guard now > 0, !(k == out[v].count - 1) else { continue }
                let c = chord(at: n.at), root = v == 3 && spans.contains { abs($0.at - n.at) < 0.01 }, short = n.len < 0.6 && n.at.truncatingRemainder(dividingBy: 1) > 0.4
                if root { continue }  // the bass keeps its note on the change of the chord
                let ok = short && v != 3 ? Theory.local(key, c) : Set(c.pcs), top = sounding(v - 1, n.at) ?? 127, floor = sounding(v + 1, n.at) ?? 0
                func price(_ p: Int) -> Int {
                    var x = abs(p - n.p) + hollow(v, k, p) * 40 + (p > top ? 12 : 0) + (p < floor ? 12 : 0)
                    for j in [k - 1, k + 1] where out[v].indices.contains(j) { let d = abs(out[v][j].p - p); x += d > 9 ? 25 : d == 0 ? 2 : 0 }
                    return x
                }
                if let p = (max(who[v].low, n.p - 9)...min(who[v].high, n.p + 9)).filter({ ok.contains($0 % 12) }).min(by: { price($0) < price($1) }), hollow(v, k, p) < now { out[v][k].p = p }
            } }
        }
        return out
    }

    /// One note at a time: a note ends where the next one begins.
    private func single(_ notes: [Note]) -> [Note] {
        var out = [Note]()
        let length = Double(bars) * bar
        for n in notes.sorted(by: { $0.at < $1.at }) where n.at > -0.01 && n.at < length - 0.05 {
            if let l = out.last { if n.at - l.at < 0.05 { continue }; if l.at + l.len > n.at { out[out.count - 1].len = n.at - l.at } }
            var n = n; n.len = min(n.len, length - n.at); out.append(n)
        }
        return out
    }
}
