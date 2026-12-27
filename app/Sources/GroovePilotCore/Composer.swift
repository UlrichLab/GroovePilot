import Foundation

struct Note: Equatable { var p: Int, at: Double, len: Double, vel: Double }

/// Writes parts from rules: voice leading, motifs, bass and drum patterns. No AI. Beats are quarter notes.
struct Composer {
    let key: Key, style: Style?, bars: Int, bar: Double, plan: [[Chord]]
    var dice: Dice
    /// Which version: other versions start in another inversion.
    var turn = 0
    /// The voicing the sentence asked for; without one the style decides.
    var voicing: String?
    /// Order of an arpeggio, if the sentence names one.
    var order: String?
    var power: Bool { style.map { Form.family($0.id) == .rock && $0.id != "postrock" } ?? false }

    /// The chords one after the other with their place.
    var spans: [(at: Double, len: Double, chord: Chord)] {
        (0..<bars).flatMap { b -> [(at: Double, len: Double, chord: Chord)] in
            let c = plan[b % plan.count], each = bar / Double(c.count)
            return c.enumerated().map { (Double(b) * bar + Double($0.offset) * each, each, $0.element) }
        }
    }
    func chord(at t: Double) -> Chord { let s = spans; return (s.last { $0.at <= t + 1e-6 } ?? s[0]).chord }

    // MARK: chords

    /// Four voices like a chorale: smooth, no parallel fifths or octaves, leading tone and seventh resolve.
    /// Dynamic programming over all allowed settings, so the whole line is best, not just the next step.
    func voices() -> [[Int]] {
        let list = spans.map(\.chord)
        let all = list.map { settings($0) }
        var cost = [all[0].map { Double(abs($0[0] - 70)) * 0.3 }], from = [[Int]]()
        for i in 1..<max(list.count, 1) where i < list.count {
            var c = [Double](), f = [Int]()
            for now in all[i] {
                var best = Double.infinity, k = 0
                for (j, before) in all[i - 1].enumerated() where cost[i - 1][j] < best {
                    let x = cost[i - 1][j] + move(before, now, list[i - 1], list[i])
                    if x < best { best = x; k = j }
                }
                c.append(best + Double(abs(now[0] - 70)) * 0.15); f.append(k)
            }
            cost.append(c); from.append(f)
        }
        var k = cost.last!.indices.min { cost.last![$0] < cost.last![$1] }!, out = [all.last![k]]
        for i in stride(from: list.count - 1, to: 0, by: -1) { k = from[i - 1][k]; out.append(all[i - 1][k]) }
        return out.reversed()
    }

    /// soprano, alto, tenor, bass
    private func settings(_ c: Chord) -> [[Int]] {
        let pcs = c.pcs, lead = (key.root + 11) % 12
        // what must sound: third and seventh always, then the root, colours before the fifth
        let must = Set([c.third, c.seventh].compactMap { $0 })
        var out = [[Int]]()
        for b in 40...60 where b % 12 == c.low {
            for t in max(48, b)...67 where pcs.contains(t % 12) {
                for a in max(55, t)...min(74, t + 12) where pcs.contains(a % 12) {
                    for s in max(60, a)...min(81, a + 12) where pcs.contains(s % 12) {
                        let have = [s, a, t, b].map { $0 % 12 }
                        guard must.isSubset(of: Set(have)), pcs.count > 3 || Set(have).count >= min(3, pcs.count) else { continue }
                        if pcs.contains(lead), c.third == lead, have.filter({ $0 == lead }).count > 1 { continue }
                        if let v = c.seventh, have.filter({ $0 == v }).count > 1 { continue }
                        out.append([s, a, t, b])
                    }
                }
            }
        }
        return out.isEmpty ? [[72, 67, 60, 48].map { p in (0...6).map { p + $0 }.first { pcs.contains($0 % 12) } ?? p }] : out
    }

    func move(_ x: [Int], _ y: [Int], _ from: Chord, _ to: Chord) -> Double {
        var c = 0.0
        for v in 0..<4 {
            let d = abs(y[v] - x[v]), upper = v < 3
            c += Double(d) * (upper ? 1 : 0.35)
            if upper && d > 7 { c += 12 }
            if d == 6 { c += 4 }
            if v > 0, y[v] > x[v - 1] || y[v - 1] < x[v] { c += 8 }  // voices overlap
        }
        if x == y { return from == to ? 0 : c + 3 }
        for i in 0..<4 { for j in i + 1..<4 where x[i] != y[i] && x[j] != y[j] {
            let a = (x[i] - x[j]) % 12, b = (y[i] - y[j]) % 12
            if a == b, a == 0 || a == 7 { c += 60 }
        } }
        let lead = (key.root + 11) % 12
        if from.third == lead, to.root == key.root {
            for v in 0..<3 where x[v] % 12 == lead && y[v] != x[v] + 1 { c += v == 0 ? 25 : 8 }
        }
        if let s = from.seventh, from.root != to.root { for v in 0..<4 where x[v] % 12 == s && ![0, 1, 2].contains(x[v] - y[v]) { c += 14 } }
        return c
    }

    /// Close position for one hand, nearest to the last chord. With a bass below, big chords go without root and fifth.
    func hands(_ i: Instrument, bassBelow: Bool) -> [[Int]] {
        if let id = voicing ?? usual, let led = led(i, id, bassBelow: bassBelow) { return led }
        return close(i, bassBelow: bassBelow)
    }

    var usual: String? { power ? nil : Voicing.usual(style) }
    /// The chords this voicing has no form for.
    func unfit(_ id: String) -> [String] {
        var out = [String]()
        for s in spans where Voicing.options(s.chord, id, scale: Theory.local(key, s.chord), 48...84).isEmpty { let l = s.chord.label(key.flats); if !out.contains(l) { out.append(l) } }
        return out
    }

    /// Chords in one voicing, led smoothly. A chord the voicing has no form for is played close.
    func led(_ i: Instrument, _ id: String, bassBelow: Bool) -> [[Int]]? {
        let list = spans, plain = close(i, bassBelow: bassBelow, power: false), under = !bassBelow && !Voicing.hasRoot(id)
        // a voicing without the root needs one below when nobody else plays it
        let floor = under ? min(i.to - 12, max(i.from, 48)) : i.from, range = floor...max(floor + 12, min(i.high, i.to + 5))
        var fits = false
        let all = list.enumerated().map { n, s -> [[Int]] in
            let o = Voicing.options(s.chord, id, scale: Theory.local(key, s.chord), range)
            if !o.isEmpty { fits = true; return o }
            if id == "upper" { let r = Voicing.options(s.chord, "rootlessspread", scale: Theory.local(key, s.chord), range); if !r.isEmpty { return r } }
            let wide = Voicing.options(s.chord, "close", scale: Set(key.pcs), range)
            return wide.isEmpty ? [plain[n]] : wide
        }
        guard fits else { return voicing == nil ? nil : plain }
        let middle = Double(range.lowerBound + range.upperBound) / 2 - 2 + [0, 4, -4, 7][turn % 4]
        return zip(list, Voicing.path(all, middle: middle)).map { s, v in
            guard under else { return v }
            var low = 36 + s.chord.low; while low < i.low { low += 12 }
            return low < v[0] - 2 ? [low] + v : v
        }
    }

    private func close(_ i: Instrument, bassBelow: Bool, power: Bool? = nil) -> [[Int]] {
        let power = power ?? self.power
        var last: [Int]?, out = [[Int]]()
        for s in spans {
            var t = s.chord.tones
            if power { let low = (i.from...i.from + 11).first { $0 % 12 == s.chord.root }!; out.append([low, low + (s.chord.tones.contains(6) && !s.chord.tones.contains(7) ? 6 : 7), low + 12]); continue }
            if t.count > 4 { t.removeAll { $0 == 7 || $0 == 8 && s.chord.kind != "aug7" } }
            if t.count > 4 || (t.count > 3 && bassBelow && style?.swing == "T") { t.removeAll { $0 == 0 } }
            let pcs = t.map { (s.chord.root + $0) % 12 }
            var options = [[Int]]()
            for low in i.from...max(i.from, i.to - 12) where pcs.contains(low % 12) {
                let up = pcs.map { pc in low + (pc - low % 12 + 12) % 12 }.sorted()
                if up.last! <= i.high { options.append(up) }
            }
            let middle = Double(i.from + i.to) / 2 - 3 + [0, 5, -5, 9][turn % 4]
            let mean = { (v: [Int]) in Double(v.reduce(0, +)) / Double(v.count) }
            let pick = options.min { a, b in score(a, last, middle, mean) < score(b, last, middle, mean) } ?? pcs.map { 60 + $0 }.sorted()
            last = pick; out.append(pick)
        }
        return out
    }
    private func score(_ v: [Int], _ last: [Int]?, _ middle: Double, _ mean: ([Int]) -> Double) -> Double {
        let drift = abs(mean(v) - middle) * 0.25
        guard let last else { return drift }
        return v.reduce(0.0) { s, x in s + Double(last.map { abs($0 - x) }.min()!) } + drift
    }

    mutating func chords(_ i: Instrument, pattern name: String, bassBelow: Bool) -> [Note] {
        let voiced = hands(i, bassBelow: bassBelow), pattern = Styles.comps[name] ?? Styles.comps["hold"]!
        var out = [Note]()
        if pattern.hasPrefix("arp:") {
            let c = pattern.split(separator: ":"), g = c[2] == "1/16" ? 0.25 : 0.5
            // the figure of eight steps is drawn once and kept, that makes it a figure
            let figure = turn == 0 && Form.family(style?.id) != .club ? nil : (0..<8).map { $0 == 0 ? 0 : Int.random(in: 0...4, using: &dice) }, gaps = Set((1..<8).filter { _ in figure != nil && dice.chance(0.15) })
            for (s, v) in zip(spans, voiced) {
                let order: [Int]
                switch self.order ?? (figure == nil ? String(c[1]) : "figure") {
                case "up": order = v + [v[0] + 12]
                case "down": order = ([v[0] + 12] + v.reversed())
                case "downup": order = v.reversed() + v.dropFirst().dropLast()
                case "converge": order = v.indices.map { $0 % 2 == 0 ? v[$0 / 2] : v[v.count - 1 - $0 / 2] }
                case "diverge": order = v.indices.map { $0 % 2 == 0 ? v[$0 / 2] : v[v.count - 1 - $0 / 2] }.reversed()
                case "thumb": order = v.dropFirst().flatMap { [v[0], $0] }
                case "pinky": order = v.dropLast().flatMap { [$0, v[v.count - 1]] }
                case "figure": let wide = v + [v[0] + 12, v[min(1, v.count - 1)] + 12]; order = figure!.map { wide[$0 % wide.count] }
                case "alberti": order = v.count > 2 ? [v[0], v[v.count - 1], v[1], v[v.count - 1]] : v
                case "updown": order = v + (v.count > 2 ? [v[0] + 12] + v.dropFirst().reversed() : [])
                default: order = v + [v[0] + 12]
                }
                for k in 0..<Int((s.len / g).rounded()) where !gaps.contains(k % 8) {
                    out.append(Note(p: order[k % order.count], at: s.at + Double(k) * g, len: g * 0.95, vel: accent(s.at + Double(k) * g, 78)))
                }
            }
            return fit(out, i)
        }
        guard let hits = place(pattern, perBar: Form.compsPerBar[name]) else {
            for (s, v) in zip(spans, voiced) { out += v.map { Note(p: $0, at: s.at, len: s.len * 0.98, vel: 76) } }
            return fit(out, i)
        }
        let starts = spans.map(\.at)
        for h in hits {
            let k = starts.lastIndex { $0 <= h.at + 1e-6 } ?? 0
            let end = k + 1 < starts.count && name != "bossa" ? starts[k + 1] : .infinity
            let len = min(h.len, end - h.at) * (h.len > 1 ? 0.97 : 0.8), v = accent(h.at, h.c == "X" ? 96 : 80)
            if h.c == "b" {
                var low = 36 + spans[k].chord.low; while low < max(i.low, 33) { low += 12 }
                out.append(Note(p: low, at: h.at, len: len, vel: v + 4))
            } else { out += voiced[k].map { Note(p: $0, at: h.at, len: len, vel: v) } }
        }
        // a chord that no hit of the pattern reaches still has to sound
        for (s, v) in zip(spans, voiced) where !hits.contains(where: { $0.at >= s.at - 1e-6 && $0.at < s.at + s.len - 1e-6 }) { out += v.map { Note(p: $0, at: s.at, len: s.len * 0.9, vel: 72) } }
        return fit(out, i)
    }

    /// Reads "x--.r---" onto all bars; nil when the pattern was made for another meter.
    private mutating func place(_ pattern: String, perBar: [String]? = nil) -> [(at: Double, len: Double, c: Character)]? {
        var a = Array(pattern); let steps = a.count, step = bar / Double(steps)
        guard steps == 16 && bar == 4 || steps == 12 && bar == 4 || steps == 3 && bar == 3 else { return nil }
        var out = [(at: Double, len: Double, c: Character)]()
        for b in 0..<bars { if let p = perBar { a = Array(dice.pick(p)) }; for k in 0..<steps where a[k] != "." && a[k] != "-" {
            var n = 1
            while k + n < steps, a[k + n] == "-" { n += 1 }
            out.append((Double(b) * bar + Double(k) * step, Double(n) * step, a[k]))
        } }
        return out
    }

    private mutating func accent(_ t: Double, _ v: Double) -> Double {
        let inBar = t.truncatingRemainder(dividingBy: bar)
        return v + (inBar < 0.01 ? 8 : inBar == inBar.rounded() ? 2 : -5) + Double.random(in: -4...4, using: &dice)
    }

    // MARK: bass

    mutating func bass(_ i: Instrument, pattern name: String) -> [Note] {
        let list = spans
        if name == "walk", bar == bar.rounded() { return walking(i) }
        if name.hasPrefix("acid"), bar == 4 { return acid(i) }
        guard let hits = place(Styles.basses[name] ?? "") else {
            return fit(list.map { Note(p: low($0.chord.low, i), at: $0.at, len: $0.len * 0.95, vel: 92) }, i)
        }
        var out = [Note]()
        for h in hits {
            let k = list.lastIndex { $0.at <= h.at + 1e-6 } ?? 0, c = list[k].chord, root = low(c.low, i), fresh = abs(list[k].at - h.at) < 1e-6
            let next = list[(k + 1) % list.count].chord
            func tone(_ wanted: [Int], _ other: Int) -> Int { c.tones.map { $0 % 12 }.first { wanted.contains($0) } ?? other }
            var p = root
            switch h.c {
            case _ where fresh && list[k].len < bar: p = root  // two chords in a bar: each starts on its root
            case "3": p = root + tone([3, 4], tone([2, 5], 7))
            case "5": p = root + tone([6, 7, 8], 7)
            case "6": p = root + 9
            case "7": p = root + tone([10, 11, 9], 10)
            case "8": p = root + 12
            case "n": p = low(next.low, i)
            case "a":
                let to = low(next.low, i), scale = Theory.local(key, c)
                p = [to - 1, to + 1, to - 2, to + 2].filter { scale.contains(($0 % 12 + 12) % 12) || abs($0 - to) == 1 }.min { abs($0 - root) < abs($1 - root) } ?? to - 1
            default: break
            }
            // a turn at the end of every fourth bar keeps a loop alive
            let turnBar = Int(h.at / bar) % 4 == 3 && h.at.truncatingRemainder(dividingBy: bar) >= bar - 1.01 && bar == 4 && [.club, .hiphop, .latin].contains(Form.family(style?.id))
            if turnBar, h.c == "r" || h.c == "R", dice.chance(0.6) { p = dice.pick([root + 12, root + tone([6, 7, 8], 7), root + tone([10, 11], 10)]) }
            // further versions answer in another place
            if turn > 0, !turnBar, Int(h.at / bar) % 2 == turn % 2, h.at.truncatingRemainder(dividingBy: bar) > 0.01, h.c == "r" || h.c == "R", Int(h.at * 4) % 5 == turn % 5 { p = root + (turn % 3 == 0 ? tone([6, 7, 8], 7) : 12) }
            out.append(Note(p: p, at: h.at, len: h.len * (h.len > 1 ? 0.95 : 0.85), vel: accent(h.at, h.c == "r" ? 86 : 98)))
        }
        return fit(out, i)
    }
    /// The root in the lowest comfortable octave.
    private func low(_ pc: Int, _ i: Instrument) -> Int { (i.from..<i.from + 12).first { $0 % 12 == (pc % 12 + 12) % 12 }! }

    // MARK: melody

    private static let cells: [String: [Double: [[Double]]]] = [
        "l": [4: [[2, 2], [3, 1], [2, 1, 1], [1, 1, 2]], 3: [[3], [2, 1]]],
        "m": [4: [[1, 1, 1, 1], [1.5, 0.5, 2], [1, 0.5, 0.5, 2], [1.5, 0.5, 1, 1], [0.5, 0.5, 1, 2]], 3: [[1, 1, 1], [2, 1], [1.5, 0.5, 1], [2, 0.5, 0.5]]],
        "h": [4: [[1, 0.5, 0.5, 1, 0.5, 0.5], [0.5, 0.5, 0.5, 0.5, 1, 1], [1.5, 0.5, 0.5, 0.5, 1], [0.5, 1, 0.5, 0.5, 0.5, 1]], 3: [[0.5, 0.5, 1, 1], [1, 0.5, 0.5, 0.5, 0.5], [1.5, 0.5, 0.5, 0.5]]],
        "x": [4: [[0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5], [0.5, 0.5, 0.5, 0.5, 1, 0.5, 0.5], [1, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5]], 3: [[0.5, 0.5, 0.5, 0.5, 0.5, 0.5]]],
        "s": [4: [[0.75, 0.75, 0.5, 0.75, 0.75, 0.5], [0.75, 0.75, 0.5, 2], [1.5, 1.5, 1], [0.5, 0.75, 0.75, 1, 1]], 3: [[0.75, 0.75, 1.5], [1.5, 1.5]]]]

    private mutating func rhythm(_ density: String) -> [Double] {
        if let c = Composer.cells[density]?[bar] { return dice.pick(c) }
        var left = bar, out = [Double]()
        while left > 1e-6 { let n = min(left, dice.pick(density == "l" ? [1, 2] : density == "x" ? [0.5] : [1, 0.5, 0.5, 1])); out.append(n); left -= n }
        return out
    }

    /// Motif and answer over four bars, shaped by the kind of music: periods for songs, a two-bar riff for the club, call and rest for blues,
    /// sequences for baroque, running lines with approach notes for jazz. Strong and long notes are chord tones, the rest walks.
    mutating func melody(_ i: Instrument, density: String, lift: Int = 0, against bass: [Note] = []) -> [Note] {
        let family = Form.family(style?.id), home = style.map { Form.tune($0.id, key) } ?? key, blue = home.scale.id == "minorblues"
        let a = rhythm(density), b = rhythm(density), c = rhythm(density)
        func shape(_ n: Int, _ d: inout Dice) -> [Int] {
            var out = [0], up = d.chance(0.6)
            while out.count < n { if d.chance(0.35) { up.toggle() }; out.append(out.last! + (up ? 1 : -1) * (d.chance(0.2) ? 2 : 1)) }
            return out.map { max(-4, min(4, $0)) }
        }
        let sa = shape(a.count, &dice), sb = shape(b.count, &dice), sc = shape(c.count, &dice)
        let middle = Double(i.from + i.to) / 2 + Double(lift), swing = min(7, Double(i.to - i.from) / 3), pickup = family == .pop || family == .art ? dice.chance(0.4) : false
        var out = [Note](), last: Int?, lastTime = 0.0
        for n in 0..<bars {
            let place = n % 4, closing = n == bars - 1, half = place == 3 && !closing
            var r = a, s = sa, height = 0
            switch family {
            case .club: (r, s) = n % 2 == 0 ? (a, sa) : (b, sb); if place == 3 { s = s.map { $0 + 1 } }          // riff with a lifted answer
            case .blues: if n % 4 == 2 { (r, s) = (b, sb) }                                                     // call, rest, answer
            case .art where style?.id == "baroque": height = -place; (r, s) = (a, sa)                            // falling sequence
            case .jazz: (r, s) = dice.pick([(a, sa), (b, sb), (c, sc)]); if dice.chance(0.3) { s = s.map { -$0 } }  // lines, sometimes mirrored
            default:
                (r, s) = place == 2 ? (dice.chance(0.6) ? (a, sa) : (c, sc)) : place == 1 ? (b, sb) : (a, sa)
                if n >= 4, place == 0, dice.chance(0.3) { s = s.map { -$0 } }                                    // inversion in the second phrase
            }
            let rests = family == .blues && place == 1 || family == .hiphop && place == 3 && !closing
            if closing { (r, s) = ([bar], [0]) } else if half, family != .club, family != .jazz { (r, s) = (bar >= 3 ? [1, bar - 1] : [bar], bar >= 3 ? [1, 0] : [0]) }
            if rests { (r, s) = ([1], [0]) }
            let arch = sin(Double(n % 8) / 7 * .pi) * swing - swing / 3
            var t = Double(n) * bar
            for (k, len) in r.enumerated() {
                let ch = chord(at: t), chordScale = Theory.local(key, ch), inBar = t - Double(n) * bar
                var scale = home == key ? chordScale : Set(home.pcs)
                if home != key, !blue { scale = scale.filter { pc in !ch.pcs.contains { ($0 + 11) % 12 == pc || ($0 + 1) % 12 == pc } || ch.pcs.contains(pc) } }
                let strong = inBar < 0.01 || len >= 1.5 || (bar == 4 && abs(inBar - 2) < 0.01)
                var allowed = strong ? Set(ch.tones.filter { $0 < 12 }.map { (ch.root + $0) % 12 }) : scale
                if closing { allowed = ch.pcs.contains(key.root) ? [key.root] : [ch.root] }
                let range = max(i.low, i.from + min(0, lift))...min(i.high, i.to + max(0, min(lift, 4)))
                let ladder = range.filter { allowed.contains($0 % 12) }, steps = range.filter { scale.contains($0 % 12) || ch.pcs.contains($0 % 12) }
                let base = steps.indices.min { abs(Double(steps[$0]) - middle - arch) < abs(Double(steps[$1]) - middle - arch) } ?? 0
                var want = steps.isEmpty ? Int(middle) : steps[max(0, min(steps.count - 1, base + s[k] + height))]
                if let l = last, abs(want - l) > 7 { want = l + (want > l ? 5 : -5) }
                // parallel fifths and octaves with the bass across the bar line sound hollow
                func hollow(_ p: Int) -> Int {
                    guard strong, let l = out.last?.p ?? last, l != p, let x = bass.last(where: { $0.at < t - 0.01 })?.p, let y = bass.last(where: { $0.at <= t + 0.01 })?.p, x != y else { return 0 }
                    let before = (l - x) % 12, now = (p - y) % 12
                    return before == now && (now == 0 || now == 7) ? 24 : 0
                }
                let p = ladder.min { x, y in cost(x, want, last) + hollow(x) < cost(y, want, last) + hollow(y) } ?? want
                // jazz: slide into a strong note from a half step
                if family == .jazz, strong, k > 0, let l = out.last, l.len <= 0.6, l.p != p, dice.chance(0.45), p - 1 >= i.low, abs(p - 1 - (out.count > 1 ? out[out.count - 2].p : p)) <= 7 { out[out.count - 1].p = p + (dice.chance(0.7) ? -1 : 1) }
                let breath = (half || closing || rests) && k == r.count - 1
                out.append(Note(p: p, at: t, len: len * (breath && len > 1 ? 0.8 : 0.95), vel: accent(t, 88) + arch))
                last = p; lastTime = t; t += len
            }
            // an upbeat into the next phrase
            if pickup, half, let l = out.last, l.len > 1.4, bar >= 3 {
                out[out.count - 1].len = l.len - 1
                let up = (l.p - 5...l.p + 5).filter { Theory.local(key, chord(at: t - 0.5)).contains($0 % 12) && $0 >= i.low && $0 <= i.high && $0 != l.p }
                if let q = up.min(by: { abs($0 - l.p - 2) < abs($1 - l.p - 2) }) { out.append(Note(p: q, at: Double(n + 1) * bar - 0.5, len: 0.45, vel: 78)); last = q }
            }
        }
        return fit(out, i)
    }
    private func cost(_ x: Int, _ want: Int, _ last: Int?) -> Int {
        guard let l = last else { return abs(x - want) * 2 }
        let leap = abs(x - l)
        return abs(x - want) * 2 + (x == l ? 2 : 0) + (leap > 9 ? 20 : leap == 6 ? 6 : 0)
    }

    // MARK: ensemble

    /// One voice of the four-part setting for an instrument: moved by octaves into its range, equal notes tied.
    func line(_ v: Int, _ set: [[Int]], _ i: Instrument, down: Bool = false, playing: String?) -> [Note] {
        let raw = set.map { $0[v] - (down ? 12 : 0) }
        let shift = [0, -12, 12, -24, 24].min { a, b in off(raw, a, i) < off(raw, b, i) }!
        var out = [Note]()
        for (s, p) in zip(spans, raw) {
            if playing == nil, let l = out.last, l.p == p + shift, l.at + l.len > s.at - 0.3, s.at.truncatingRemainder(dividingBy: bar * 2) > 0.01 { out[out.count - 1].len = s.at + s.len * 0.96 - l.at; continue }
            out.append(Note(p: p + shift, at: s.at, len: s.len * 0.96, vel: 74))
        }
        return articulate(fit(out, i), playing)
    }
    private func off(_ raw: [Int], _ s: Int, _ i: Instrument) -> Int { raw.reduce(0) { $0 + max(0, i.from - $1 - s) + max(0, $1 + s - i.to) } + abs(s) / 12 }

    func articulate(_ notes: [Note], _ playing: String?) -> [Note] {
        guard let playing, !playing.isEmpty else { return notes }
        let g = playing == "tremolo" ? 0.125 : playing == "pizzicato" ? 1.0 : 0.5, length = playing == "tremolo" ? 0.12 : 0.25
        return notes.flatMap { n -> [Note] in
            let count = max(1, Int((n.len / g).rounded()))
            return (0..<count).map { Note(p: n.p, at: n.at + Double($0) * g, len: length, vel: n.vel + ($0 % 2 == 0 ? 8 : 0)) }
        }
    }

    /// Timpani: root and fifth where the harmony arrives.
    func hits(_ i: Instrument) -> [Note] {
        var out = [Note]()
        for s in spans {
            let root = (i.from...i.to).first { $0 % 12 == s.chord.low } ?? i.from
            out.append(Note(p: root, at: s.at, len: 0.5, vel: 96))
            let n = Int((s.at / bar).rounded(.down))
            if n % 4 == 3, s.len == bar, bar >= 3 { for k in 0..<4 { out.append(Note(p: root, at: s.at + bar - 1 + Double(k) * 0.25, len: 0.2, vel: 62 + Double(k) * 10)) } }
        }
        return fit(out, i)
    }

    // MARK: drums and scale

    /// nil when the pattern belongs to another meter. The names stay, so an existing rack can find its own pads.
    mutating func drums(_ name: String) -> [(sound: String, note: Note)]? {
        guard let b = Styles.beats[name] else { return nil }
        let step = b.steps == 7 || b.steps == 10 || b.steps == 6 ? 0.5 : b.steps == 9 ? 1 / 3.0 : b.steps == 3 ? 1 : b.steps == 12 ? 1 / 3.0 : 0.25
        guard abs(Double(b.steps) * step - bar) < 1e-6 else { return nil }
        var out = [(sound: String, note: Note)]()
        for n in 0..<bars {
            let fill = b.fill && n % 4 == 3 && bar == 4
            for (sound, patterns) in b.lines {
                for (k, c) in patterns[n % patterns.count].enumerated() where c != "." {
                    let t = Double(k) * step
                    if fill, t >= 3, sound != "kick" { continue }
                    out.append((sound, Note(p: 0, at: Double(n) * bar + t, len: min(step, 0.25), vel: ["X": 116.0, "x": 96, "o": 48][c]! + Double.random(in: -5...5, using: &dice))))
                }
            }
            if fill {
                let run = dice.pick([["snare", "snare", "tomhigh", "tomlow"], ["snare", "tomhigh", "tommid", "tomlow"], ["snare", "snare", "snare", "snare"]])
                for (k, s) in run.enumerated() { out.append((s, Note(p: 0, at: Double(n) * bar + 3 + Double(k) * 0.25, len: 0.2, vel: 84 + Double(k) * 9))) }
            }
        }
        // clubs: every eighth bar the kick steps out and a short roll leads on
        if !b.fill, bar == 4, bars >= 8, Form.family(style?.id) == .club {
            for n in stride(from: 7, to: bars, by: 8) {
                let end = Double(n + 1) * bar
                out.removeAll { $0.sound == "kick" && $0.note.at >= end - 1.01 && $0.note.at < end }
                for k in 0..<4 { out.append((k % 2 == 0 ? "clap" : "snare", Note(p: 0, at: end - 1 + Double(k) * 0.25, len: 0.2, vel: 58 + Double(k) * 12))) }
            }
        }
        if b.fill { out.append(("crash", Note(p: 0, at: 0, len: 1, vel: 100))) }
        return out
    }

    func scaleRun(_ i: Instrument) -> [Note] {
        let start = (i.from...i.from + 11).first { $0 % 12 == key.root }!, up = key.scale.steps.map { start + $0 } + [start + 12]
        let run = up + up.dropLast().reversed()
        return run.enumerated().map { Note(p: $0.element, at: Double($0.offset) * 0.5, len: 0.45, vel: 90) }
    }

    /// Never outside what the instrument can play: whole octaves back into the range.
    func fit(_ notes: [Note], _ i: Instrument) -> [Note] {
        notes.map { n in
            var n = n
            while n.p < i.low { n.p += 12 }; while n.p > i.high { n.p -= 12 }
            n.vel = max(20, min(122, n.vel)); return n
        }
    }

    /// Triplet eighths: the second eighth of each beat comes later.
    static func swung(_ notes: [Note]) -> [Note] {
        func at(_ t: Double) -> Double { let f = t - t.rounded(.down); return abs(f - 0.5) < 0.01 ? t + 1 / 6.0 : t }
        return notes.map { n in var n = n; let end = at(n.at + n.len); n.at = at(n.at); n.len = max(0.1, end - n.at); return n }
    }
}

/// A standard MIDI file (format 1): one tempo track, then one track per part.
enum MidiFile {
    static func data(tempo: Double, meter: String, tracks: [(name: String, notes: [Note], drums: Bool)]) -> Data {
        func be(_ v: Int, _ n: Int) -> [UInt8] { (0..<n).reversed().map { UInt8(v >> ($0 * 8) & 255) } }
        func variable(_ v: Int) -> [UInt8] {
            var out = [UInt8(v & 127)], x = v >> 7
            while x > 0 { out.insert(UInt8(x & 127) | 128, at: 0); x >>= 7 }
            return out
        }
        func chunk(_ id: String, _ body: [UInt8]) -> [UInt8] { Array(id.utf8) + be(body.count, 4) + body }
        let m = meter.split(separator: "/").compactMap { Int($0) }
        let head: [UInt8] = [0, 0xFF, 0x51, 3] + be(Int(60_000_000 / max(tempo, 1)), 3) + [0, 0xFF, 0x58, 4, UInt8(m.first ?? 4), UInt8((m.last ?? 4).trailingZeroBitCount), 24, 8, 0, 0xFF, 0x2F, 0]
        var out = chunk("MThd", be(1, 2) + be(tracks.count + 1, 2) + be(480, 2)) + chunk("MTrk", head)
        var channel = 0
        for t in tracks {
            let ch = t.drums ? 9 : channel % 16
            if !t.drums { channel += 1; if channel % 16 == 9 { channel += 1 } }
            var events = [(Int, Int, [UInt8])]()  // note-offs before note-ons at the same place
            for n in t.notes {
                let a = Int((n.at * 480).rounded()), b = max(a + 1, Int(((n.at + n.len) * 480).rounded()))
                events.append((a, 1, [UInt8(0x90 | ch), UInt8(n.p), UInt8(max(1, min(127, n.vel)))])); events.append((b, 0, [UInt8(0x80 | ch), UInt8(n.p), 0]))
            }
            events.sort { ($0.0, $0.1) < ($1.0, $1.1) }
            let name = Array(t.name.utf8)
            var body: [UInt8] = [0, 0xFF, 3] + variable(name.count) + name, last = 0
            for e in events { body += variable(e.0 - last) + e.2; last = e.0 }
            out += chunk("MTrk", body + [0, 0xFF, 0x2F, 0])
        }
        return Data(out)
    }
}
