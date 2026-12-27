import Foundation

/// How the notes of a chord are spread over the keyboard. Templates, spacings and low interval limits follow Tonal (MIT licence, see docs/THIRD-PARTY.md).
struct VoicingStyle { let id: String, de: String, en: String, words: String; var label: String { L(de, en) } }

enum Voicing {
    /// The words are a pattern for the sentence; longer names come first.
    static let styles: [VoicingStyle] = [
        VoicingStyle(id: "drop24", de: "Drop 2 & 4", en: "Drop 2 & 4", words: "drop ?2 ?(?:und|and|&|\\+)? ?4"),
        VoicingStyle(id: "drop2", de: "Drop 2", en: "Drop 2", words: "drop ?2|drop two|drop zwei"),
        VoicingStyle(id: "drop3", de: "Drop 3", en: "Drop 3", words: "drop ?3|drop three|drop drei"),
        VoicingStyle(id: "rootlessspread", de: "Rootless, weit", en: "Rootless, spread", words: "rootless spread|spread rootless|weite[ns]? rootless|rootless weit|rootless in weiter lage"),
        VoicingStyle(id: "rootless", de: "Rootless", en: "Rootless", words: "rootless|ohne grundton|grundtonlose?[nrs]?|left hand|linke hand|bill evans"),
        VoicingStyle(id: "shell", de: "Shell", en: "Shell", words: "shells?|bud powell"),
        VoicingStyle(id: "guide", de: "Leittöne", en: "Guide tones", words: "guide ?tones?|leittöne[n]?|leitton"),
        VoicingStyle(id: "sowhat", de: "So What", en: "So What", words: "so what"),
        VoicingStyle(id: "fourths", de: "Quarten", en: "Fourths", words: "quarten|quart|quartal|quartakkorde[n]?|fourths|in fourths|mccoy tyner"),
        VoicingStyle(id: "upper", de: "Upper Structure", en: "Upper structure", words: "upper ?structures?(?: triads?)?|dreiklang über dominante"),
        VoicingStyle(id: "slash", de: "Dreiklang über Grundton", en: "Triad over root", words: "triad over (?:the )?root|dreiklang über (?:dem )?grundton"),
        VoicingStyle(id: "block", de: "Blockakkorde", en: "Block chords", words: "blockakkorde[n]?|block ?chords?|locked hands|george shearing"),
        VoicingStyle(id: "spread", de: "Weite Lage", en: "Spread", words: "(?:in )?weite[rn]? lage|weite[nrs]?|spread|spreads"),
        VoicingStyle(id: "open", de: "Offene Lage", en: "Open", words: "(?:in )?offene[rn]? lage|offene[nrs]?|open position|open"),
        VoicingStyle(id: "close", de: "Enge Lage", en: "Close", words: "(?:in )?enge[rn]? lage|enge[nrs]?|geschlossene[nrs]?(?: lage)?|close position|closed?")]
    static func style(_ id: String) -> VoicingStyle { styles.first { $0.id == id }! }

    enum Family { case major, minor, dominant, altered, suspended, half, diminished, other }
    static func family(_ c: Chord) -> Family {
        let t = Set(c.tones.map { $0 % 12 }), third = t.contains(4), minor = t.contains(3)
        if third, t.contains(10) { return t.contains(1) || t.contains(3) || t.contains(8) || t.contains(6) && !t.contains(7) ? .altered : .dominant }
        if third { return .major }
        if minor { return t.contains(7) ? .minor : t.contains(6) ? (t.contains(10) ? .half : .diminished) : .minor }
        return t.contains(5) || t.contains(2) ? .suspended : .other
    }

    /// Degrees from the bottom, "|" between the hands. A plain number is the chord's own degree, or the tension that suits the key.
    private static func forms(_ id: String, _ f: Family) -> [String] {
        switch (id, f) {
        case ("shell", _): return ["R-3-7", "R-7-3"]
        case ("guide", _): return ["R | 3-7", "R | 7-3"]
        case ("rootless", .major), ("rootless", .minor): return ["3-5-7-9", "7-9-3-5"]
        case ("rootless", .dominant): return ["3-13-7-9", "7-9-3-13"]
        case ("rootless", .altered): return ["3-x5-7-9", "7-9-3-x5"]
        case ("rootless", .suspended): return ["7-9-11-13", "11-13-7-9"]
        case ("rootless", .half), ("rootless", .diminished): return ["3-5-7-R", "7-R-3-5"]
        case ("rootlessspread", .major), ("rootlessspread", .minor): return ["3-7 | 9-5", "7-3 | 5-9"]
        case ("rootlessspread", .dominant): return ["3-7 | 9-13", "7-3 | 13-9"]
        case ("rootlessspread", .altered): return ["3-7 | 9-x5", "7-3 | x5-9"]
        case ("sowhat", .minor): return ["R-11-7 | 3-5"]
        case ("sowhat", .major): return ["3-13-9 | 5-7", "13-9-5 | R-3"]
        case ("sowhat", .suspended): return ["5-R-11 | 7-9"]
        case ("fourths", .major): return ["3-13-9-5-R", "7-3-13-9-5", "3-13-9"]
        case ("fourths", .minor): return ["5-R-11-7-3", "11-7-3", "R-11-7"]
        case ("fourths", .dominant): return ["7-3-13-9-5", "3-7-9-5-R", "7-3-13"]
        case ("fourths", .suspended): return ["R-11-7", "5-R-11"]
        case ("upper", .dominant): return triads(["R-3-7 | 9-#11-n13", "R-7 | n13-b9-3"])  // II and VI over the seventh chord
        case ("upper", .altered): return triads(["R-3 | #9-n5-7", "R-3 | b5-7-b9", "R-3-7 | b13-R-#9"])  // bIII, bV, bVI
        case ("slash", .major): return ["R | 3-5-7", "R | 5-7-9", "R | R-3-5"]
        case ("slash", .minor), ("slash", .dominant), ("slash", .altered): return ["R | 3-5-7", "R | R-3-5"]
        case ("slash", .suspended): return ["R | 7-9-11"]
        case ("slash", .half), ("slash", .diminished): return ["R | 3-5-7", "R | R-3-5"]
        default: return []
        }
    }
    /// The triad of the right hand in its three positions.
    private static func triads(_ forms: [String]) -> [String] {
        forms.flatMap { f -> [String] in
            let h = f.components(separatedBy: " | "), t = h[1].split(separator: "-").map(String.init)
            return (0..<3).map { h[0] + " | " + (t[$0...] + t[..<$0]).joined(separator: "-") }
        }
    }

    /// Semitones above the root for one degree, nil if the chord has nothing there.
    private static func semitones(_ degree: String, _ c: Chord, _ scale: Set<Int>) -> Int? {
        let own = Set(c.tones.map { $0 % 12 }), f = family(c)
        func first(_ l: [Int]) -> Int? { l.first(where: own.contains) }
        /// a tension: written in the chord, else the one the key has
        func tension(_ l: [Int]) -> Int? { first(l) ?? l.first { scale.contains((c.root + $0) % 12) } }
        switch degree {
        case "R": return 0
        case "3": return first([4, 3]) ?? first([5, 2])
        case "5": return first([7, 6, 8])
        case "x5": return first([6, 8]) ?? tension([8, 6]) ?? first([7])
        case "7": return first([10, 11, 9])
        case "9":
            if f == .altered { return first([1, 3, 2]) ?? tension([1, 3, 2]) ?? 1 }
            // a ninth that is foreign to the key gives way to the root
            return f == .dominant ? tension([2, 1]) ?? 2 : tension([2]) ?? 0
        case "11": return first([5]) ?? tension(f == .major ? [6] : [5])
        case "13": return f == .dominant || f == .altered ? tension([9, 8]) ?? first([7]) : tension([9]) ?? first([7])
        case "b9": return 1
        case "#9": return 3
        case "#11", "b5": return 6
        case "n5": return own.contains(7) || !own.contains(6) && !own.contains(8) ? 7 : nil
        case "b13": return 8
        case "n13": return own.contains(8) ? nil : 9
        default: return nil
        }
    }

    /// Below these notes an interval sounds muddy: semitones to the lowest allowed lower note.
    static let lowest: [Int: Int] = [1: 52, 2: 51, 3: 48, 4: 46, 5: 46, 6: 46, 7: 34, 8: 43, 9: 41, 10: 41, 11: 41, 13: 40, 14: 39, 15: 36, 16: 34]
    static func clear(_ v: [Int]) -> Bool { v.count < 2 || lowest[v[1] - v[0]].map { v[0] >= $0 } ?? true }

    /// Everything the chord allows in this voicing between two notes. Empty when the voicing has no form for the chord.
    static func options(_ c: Chord, _ id: String, scale: Set<Int>, _ range: ClosedRange<Int>) -> [[Int]] {
        var out = [[Int]]()
        let written = forms(id, family(c))
        for form in written {
            let hands = form.components(separatedBy: " | ").map { $0.split(separator: "-").map(String.init) }
            var degrees = [(pc: Int, hand: Int)](), whole = true
            for (h, hand) in hands.enumerated() { for d in hand {
                guard let s = semitones(d, c, scale) else { whole = false; continue }
                let low = degrees.isEmpty && d == "R" ? c.low : (c.root + s) % 12
                if degrees.contains(where: { $0.pc == low && $0.hand == h }) { continue }
                degrees.append((low, h))
            } }
            guard whole, degrees.count > 1 else { continue }
            for start in range where start % 12 == degrees[0].pc {
                for lift in hands.count > 1 ? [0, 12] : [0] {
                    var v = [start]
                    for k in 1..<degrees.count {
                        let base = v[k - 1] + (degrees[k].hand != degrees[k - 1].hand ? lift : 0)
                        v.append(base + ((degrees[k].pc - base) % 12 + 11) % 12 + 1)
                    }
                    if v.last! <= range.upperBound { out.append(v) }
                }
            }
        }
        if written.isEmpty { out = spaced(c, id, range) }
        let good = out.filter(clear)
        return good.isEmpty ? out : good
    }

    /// The most telling notes of a chord: third and seventh, then colours, then root and fifth.
    static func core(_ c: Chord, _ n: Int) -> [Int] {
        let t = c.tones, colour = t.filter { $0 > 12 }.reversed()
        var pick = t.filter { [3, 4, 9, 10, 11].contains($0) } + (t.contains(3) || t.contains(4) ? [] : t.filter { [2, 5].contains($0) }) + (t.contains(7) ? [] : t.filter { [6, 8].contains($0) }) + colour + [0] + t
        var seen = Set<Int>(); pick = pick.filter { seen.insert($0 % 12).inserted }
        return pick.prefix(n).map { (c.root + $0) % 12 }
    }

    private static func spaced(_ c: Chord, _ id: String, _ range: ClosedRange<Int>) -> [[Int]] {
        guard ["close", "open", "drop2", "drop3", "drop24", "block", "spread"].contains(id) else { return [] }
        var pcs = core(c, 4), out = [[Int]]()
        func stack(_ low: Int, _ order: [Int]) -> [Int] { var v = [low]; for pc in order.dropFirst() { v.append(v.last! + ((pc - v.last!) % 12 + 11) % 12 + 1) }; return v }
        if id == "spread" {  // the bass note, then wide, then closer
            let rest = pcs.filter { $0 != c.low }, fifth = (c.root + 7) % 12
            guard rest.count > 1 else { return [] }
            for a in rest { for start in range where start % 12 == c.low {
                let gap = (a - c.low + 12) % 12, first = start + (gap < 5 ? gap + 12 : gap)
                let more = rest.filter { $0 != a }.map { pc in first + ((pc - first) % 12 + 11) % 12 + 1 }.sorted()
                let v = [start, first] + more
                if v.last! <= range.upperBound, v.last! - start > 12, zip(v, v.dropFirst()).allSatisfy({ $1 - $0 <= 16 }), a == fifth || gap != 1 { out.append(v) }
            } }
            return out
        }
        // a triad gets its lowest note again on top where four voices are needed
        for low in range where pcs.contains(low % 12) {
            pcs.sort { ($0 - low % 12 + 12) % 12 < ($1 - low % 12 + 12) % 12 }
            var v = stack(low, pcs)
            if v.count == 3, ["drop3", "drop24", "block"].contains(id) { v.append(low + 12) }
            switch id {
            case "open": v = pcs.count == 3 ? [v[0], v[2], v[1] + 12] : v.count == 4 ? [v[0], v[2], v[1] + 12, v[3] + 12] : v
            case "drop2": v[v.count - 2] -= 12
            case "drop3": if v.count > 3 { v[v.count - 3] -= 12 }
            case "drop24": if v.count > 3 { v[v.count - 2] -= 12; v[v.count - 4] -= 12 }
            case "block": v = pcs.count == 3 ? v : [v.last! - 12] + v
            default: break
            }
            v.sort()
            if v[0] >= range.lowerBound, v.last! <= range.upperBound { out.append(v) }
        }
        return out
    }

    /// How far the voices travel; a top voice that leaps costs more, because the ear follows it.
    static func distance(_ a: [Int], _ b: [Int]) -> Double {
        let top = Double(abs(a.last! - b.last!))
        let moves = a.count == b.count ? zip(a, b).reduce(0.0) { $0 + Double(abs($1.0 - $1.1)) }
            : b.reduce(0.0) { s, x in s + Double(a.map { abs($0 - x) }.min()!) } * Double(max(a.count, b.count)) / Double(b.count)
        return moves + (top > 5 ? (top - 5) * 2 : 0)
    }

    /// The best way through all chords at once, not only the best next step.
    static func path(_ all: [[[Int]]], middle: Double) -> [[Int]] {
        func own(_ v: [Int]) -> Double { abs(Double(v.reduce(0, +)) / Double(v.count) - middle) * 0.6 }
        guard let first = all.first else { return [] }
        var cost = first.map { own($0) * 2 }, from = [[Int]]()
        for i in all.indices.dropFirst() {
            var c = [Double](), f = [Int]()
            for now in all[i] {
                var best = Double.infinity, k = 0
                for (j, before) in all[i - 1].enumerated() where cost[j] < best { let x = cost[j] + distance(before, now); if x < best { best = x; k = j } }
                c.append(best + own(now)); f.append(k)
            }
            cost = c; from.append(f)
        }
        var k = cost.indices.min { cost[$0] < cost[$1] }!, out = [all.last![k]]
        for i in stride(from: all.count - 1, to: 0, by: -1) { k = from[i - 1][k]; out.append(all[i - 1][k]) }
        return out.reversed()
    }

    /// What players of a style reach for when the sentence names no voicing.
    static func usual(_ style: Style?) -> String? {
        guard let style else { return nil }
        if ["modaljazz"].contains(style.id) { return "sowhat" }
        if ["impressionism"].contains(style.id) { return "fourths" }
        if ["neosoul", "rnb", "lofi", "liquid", "deephouse", "soulfulhouse", "fusion", "frenchhouse", "triphop", "bossa", "lofihouse", "vaporwave", "nudisco"].contains(style.id) || Form.family(style.id) == .jazz && !["ragtime", "dixieland", "gypsyjazz"].contains(style.id) { return "rootless" }
        return nil
    }
    static func wantsSeventh(_ id: String) -> Bool { ["rootless", "rootlessspread", "guide", "shell", "sowhat", "fourths", "upper"].contains(id) }
    /// A plain triad with the seventh its key gives it.
    static func enriched(_ c: Chord, _ scale: Set<Int>) -> Chord {
        let has = { (s: Int) in scale.contains((c.root + s) % 12) }
        let kind = ["": has(11) ? "maj7" : "7", "m": has(10) ? "m7" : "mmaj7", "dim": has(10) ? "m7b5" : "dim7", "sus4": "7sus4"][c.kind]
        guard let kind, let t = Theory.tones(kind) else { return c }
        return Chord(root: c.root, tones: t, kind: kind, bass: c.bass)
    }
    static func hasRoot(_ id: String) -> Bool { !["rootless", "rootlessspread", "fourths", "sowhat"].contains(id) }
}
