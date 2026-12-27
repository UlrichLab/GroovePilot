import Foundation

/// Questions about single chords: notes, names, scales, tensions, substitutes, voicings. After Tonal (MIT licence, see docs/THIRD-PARTY.md).
enum Harmony {
    /// Chord symbols in a text, by their capitals: "Welche Skalen passen zu G7b9?"
    static func symbols(_ text: String) -> [Chord] {
        text.split(whereSeparator: { " ,?!„“\"".contains($0) }).compactMap { w in
            guard let f = w.first, "ABCDEFGH".contains(f) else { return nil }
            return Theory.chord(String(w).trimmingCharacters(in: CharacterSet(charactersIn: ".:;")))
        }
    }
    static func flats(_ c: Chord) -> Bool { [1, 3, 5, 8, 10].contains(c.root) || [0, 2, 7].contains(c.root) && c.tones.contains(where: { [3, 10, 13, 15, 20].contains($0) }) }
    static func name(_ pc: Int, _ c: Chord) -> String { Theory.note(pc, flats: flats(c)) }
    static func spelled(_ v: [Int], _ c: Chord) -> String { v.map { name($0 % 12, c) + "\($0 / 12 - 2)" }.joined(separator: " ") }

    /// The scale a player hears around a chord without a key.
    static func scale(_ c: Chord) -> Scale {
        switch Voicing.family(c) {
        case .major, .other: return Theory.scale(c.tones.contains(18) ? "lydian" : "major")
        case .minor: return Theory.scale(c.tones.contains(11) ? "melodicminor" : "dorian")
        case .dominant, .suspended: return Theory.scale("mixolydian")
        case .altered: return Theory.scale("altered")
        case .half: return Theory.scale("locrian2")
        case .diminished: return Theory.scale("wholehalf")
        }
    }
    static func voicings(_ c: Chord) -> [(VoicingStyle, [Int])] {
        let set = Set(scale(c).steps.map { ($0 + c.root) % 12 })
        return Voicing.styles.compactMap { s in
            let root = Voicing.hasRoot(s.id), o = Voicing.options(c, s.id, scale: set, root ? 43...81 : 50...81)
            let mean = { (v: [Int]) in abs(Double(v.reduce(0, +)) / Double(v.count) - 62) }
            return o.min { mean($0) < mean($1) }.map { (s, $0) }
        }
    }

    /// Names for a set of notes, the lowest first in the list. Chords on the bass come first, rare readings last.
    static func detect(_ notes: [Int]) -> [Chord] {
        var out = [(Double, Chord)]()
        let set = Set(notes)
        guard set.count > 2, let low = notes.first else { return [] }
        for root in Array(NSOrderedSet(array: notes)) as! [Int] {
            let above = Set(set.map { ($0 - root + 12) % 12 })
            for (n, k) in Theory.kinds.enumerated() {
                let t = Set(k.1.map { $0 % 12 })
                let full = t == above, short = !full && above.count > 2 && t.subtracting(above) == [7] && above.isSubset(of: t)
                guard full || short, k.1.count > 2, !k.0.contains("no5"), k.0 != "alt7" else { continue }
                let odd = !t.contains(7) && !(t.contains(3) && t.contains(6)) && !(t.contains(4) && (t.contains(8) || t.contains(10))) || t.contains(3) && t.contains(8) || !t.contains(10) && !t.contains(11) && t.contains(9) && t.contains(5)
                out.append(((root == low ? 0 : 3) + (short ? 2.5 : 0) + (odd ? 5 : 0) + (n > 31 ? 0.5 : 0) + Double(n) / 1000, Chord(root: root, tones: k.1, kind: k.0, bass: root == low ? nil : low)))
            }
        }
        return out.sorted { $0.0 < $1.0 }.map(\.1)
    }

    private static let common = ["major", "dorian", "mixolydian", "minor", "lydian", "phrygian", "locrian", "lydiandominant", "mixolydianb6", "altered", "locrian2", "melodicminor", "lydianaugmented", "dorianb2", "harmonicminor", "phrygiandominant", "locrian6", "dorian4", "harmonicmajor", "halfwhole", "wholehalf", "wholetone"]
    /// Scales that hold every note of the chord. Those with another third, fifth or seventh beside it come later; with a key the ones nearest to it lead.
    static func scales(_ c: Chord, in key: Key?) -> [Scale] {
        let need = Set(c.tones.map { $0 % 12 }), inside = key.map { k in Set(k.pcs.map { ($0 - c.root + 12) % 12 }) }
        var allowed = need
        if need.contains(4), need.contains(10) { allowed.formUnion([1, 3, 6, 8]) }
        let slots = Set([3, 4, 6, 7, 10, 11] + (need.contains(4) ? [8] : []))
        func rank(_ s: Scale) -> Double {
            let steps = Set(s.steps), clash = steps.contains { slots.contains($0) && !allowed.contains($0) && !($0 == 6 && need.contains(4)) }
            let out = inside.map { Double(steps.subtracting($0).count) } ?? 0, place = common.firstIndex(of: s.id)
            return (out == 0 && inside != nil && steps.count == inside!.count ? -100 : 0) + (place == nil ? 200 : clash ? 100 : 0) + out * 5 + (steps.count == 7 ? 0 : 2) + Double(place ?? 40) / 20
        }
        return Theory.scales.filter { $0.id != "chromatic" && need.isSubset(of: Set($0.steps)) }.map { (rank($0), $0) }.sorted { $0.0 < $1.0 }.map(\.1)
    }

    static func tensions(_ c: Chord) -> [String] {
        let t = Set(c.tones.map { $0 % 12 }), all: [(String, Int)]
        switch Voicing.family(c) {
        case .major: all = t.contains(9) && !t.contains(11) ? [("9", 2), ("#11", 6), ("7", 11)] : t.contains(8) ? [("9", 2), ("#11", 6)] : [("9", 2), ("#11", 6), ("13", 9)]
        case .minor: all = t.contains(11) ? [("9", 2), ("11", 5), ("13", 9)] : t.contains(9) ? [("9", 2), ("11", 5), ("7", 11)] : [("9", 2), ("11", 5)]
        case .dominant, .altered: all = t.contains(8) && !t.contains(7) ? [("b9", 1), ("9", 2), ("#9", 3), ("#11", 6)] : [("b9", 1), ("9", 2), ("#9", 3), ("#11", 6), ("b13", 8), ("13", 9)]
        case .suspended: all = [("b9", 1), ("9", 2), ("13", 9)]
        case .half: all = [("9", 2), ("11", 5), ("b13", 8)]
        case .diminished: all = [("9", 2), ("11", 5), ("b13", 8), ("7", 11)]
        case .other: all = [("9", 2), ("11", 5), ("13", 9)]
        }
        return all.filter { !t.contains($0.1) }.map { t in "\(t.0) (\(t.0.hasPrefix("#") ? Theory.note((c.root + t.1) % 12, flats: false) : t.0.hasPrefix("b") ? Theory.note((c.root + t.1) % 12, flats: true) : name((c.root + t.1) % 12, c)))" }
    }

    /// What can stand in for a chord or lead into it.
    static func substitutes(_ c: Chord) -> [String] {
        let t = Set(c.tones.map { $0 % 12 }), dominant = t.contains(4) && t.contains(10)
        func n(_ s: Int, _ kind: String) -> String { let r = (c.root + s) % 12; return Theory.note(r, flats: [1, 3, 8, 10].contains(r)) + kind }
        var out = [String]()
        if dominant {
            out.append(L("Tritonus-Substitution: ", "Tritone substitute: ") + n(6, "7"))
            out.append(L("Mit ii davor: ", "With its ii: ") + n(7, t.contains(1) ? "m7b5" : "m7") + " – " + c.label(flats(c)))
            out.append(L("Verminderter Akkord: ", "Diminished chord: ") + n(4, "dim7"))
        } else if t.contains(4) {
            out.append(L("Verwandte Akkorde: ", "Related chords: ") + n(9, "m7") + ", " + n(4, "m7"))
        } else if t.contains(3), t.contains(7) { out.append(L("Verwandte Akkorde: ", "Related chords: ") + n(3, t.contains(10) ? "maj7" : "") + ", " + n(8, "maj7")) }
        if t.contains(7) {
            out.append(L("Hinführen: ", "Leading in: ") + [L("Dominante ", "dominant ") + n(7, t.contains(3) ? "7b9" : "7"), L("Tritonus ", "tritone ") + n(1, "7"), "Backdoor " + n(10, "7"), L("vermindert ", "diminished ") + n(11, "dim7")].joined(separator: ", "))
        }
        return out
    }

    static func borrowed(_ key: Key) -> [String] {
        let table: [(Int, String, String)] = key.minor ? [(0, "maj7", "I"), (2, "m7", "ii"), (5, "maj7", "IV")]
            : [(2, "m7b5", "iiø"), (3, "maj7", "bIII"), (5, "m7", "iv"), (5, "m6", "iv6"), (7, "m7", "v"), (8, "maj7", "bVI"), (10, "7", "bVII7"), (1, "maj7", "bII"), (10, "maj7", "bVII"), (0, "maj7#11", "I#11")]
        return table.map { s, k, r in Theory.note((key.root + s) % 12, flats: key.flats || [1, 3, 8, 10].contains(s)) + k + " (\(r))" }
    }

    static func answer(_ text: String) -> String? {
        let q = Parser.clean(text), list = symbols(text)
        func has(_ p: String) -> Bool { q.range(of: "(?<![\\p{L}\\d])(?:" + p + ")(?![\\p{L}\\d])", options: .regularExpression) != nil }
        guard has("welche[rsnm]?|was|wie|zeig|nenn|nenne|ersatz|what|which|show|how|substitutes?|name"), !has("spur|spuren|tracks?|clips?|noten im|plug ?ins?|preset") else { return nil }
        if has("voicings?") {
            if let c = list.first, list.count == 1 { return c.label(flats(c)) + "\n" + voicings(c).map { "\($0.0.label): \(spelled($0.1, c))" }.joined(separator: "\n") }
            if list.isEmpty, has("kennst du|gibt es|hast du|kannst du|do you know|are there|do you have|can you do") { return L("\(Voicing.styles.count) Voicings: ", "\(Voicing.styles.count) voicings: ") + Voicing.styles.map(\.label).joined(separator: " · ") + "\n" + L("Zum Beispiel „Schreib Dm7 G7 Cmaj7 in Drop 2“ oder „Zeig mir Voicings für Dm7“.", "For example “Write Dm7 G7 Cmaj7 in drop 2” or “Show me voicings for Dm7”.") }
            return nil
        }
        // which chord is C E G B?
        if has("welcher akkord|welchen akkord|what chord|which chord|wie heißt der akkord|name the chord"), let r = q.range(of: #"(?:akkord|chord)\b(.*)$"#, options: .regularExpression) {
            let words = q[r].split(separator: " ").dropFirst().map(String.init), skip = Set(["ist", "sind", "das", "hat", "haben", "die", "töne", "noten", "aus", "besteht", "ergeben", "ergibt", "is", "has", "the", "notes", "of", "made", "mit", "with", "den", "tönen", "und", "and", "bilden"])
            var pcs = [Int](), foreign = false
            for w in words where !skip.contains(w) { if let n = Theory.root(w, german: false) { pcs.append(n.0) } else { foreign = true } }
            guard !foreign, pcs.count > 1 else { return nil }
            let hits = detect(pcs)
            guard let best = hits.first else { return L("Für diese Töne kenne ich keinen Akkordnamen.", "I know no chord name for these notes.") }
            var names = [String](); for h in hits.prefix(4) { let n = h.label(flats(h)); if !names.contains(n) { names.append(n) } }
            return names[0] + (names.count > 1 ? "\n" + L("Auch lesbar als ", "Also read as ") + names.dropFirst().joined(separator: ", ") : "") + (best.bass != nil ? "\n" + L("Der Bass spielt nicht den Grundton.", "The bass does not play the root.") : "")
        }
        // borrowed chords belong to a key, not to a chord
        if has("ausleihen|geliehene[nr]?|leihakkorde|borrowed|modal interchange|borrow"), let g = Parser.match(#".*?\b(cis|dis|fis|gis|ais|des|es|ges|as|[a-h][#b]?)[ -](dur|moll|major|minor)\b.*"#, q), let r = Theory.root(g[0], german: ["dur", "moll"].contains(g[1])) {
            let s = Theory.scale(["dur", "major"].contains(g[1]) ? "major" : "minor"), key = Key(root: r.0, scale: s, flats: r.1 || Theory.flats(r.0, s))
            return key.label + ": " + borrowed(key).joined(separator: " · ")
        }
        guard list.count == 1, let c = list.first else { return nil }
        let title = c.label(flats(c))
        if has("skalen?|skala|tonleitern?|scales?") {
            var key: Key?
            if let g = Parser.match(#".* in (cis|dis|fis|gis|ais|des|es|ges|as|[a-h][#b]?)[ -](dur|moll|major|minor)\b.*"#, q), let r = Theory.root(g[0], german: ["dur", "moll"].contains(g[1])) { key = Key(root: r.0, scale: Theory.scale(["dur", "major"].contains(g[1]) ? "major" : "minor"), flats: r.1) }
            let hits = scales(c, in: key)
            guard !hits.isEmpty else { return nil }
            return title + ": " + hits.prefix(6).map { s in "\(name(c.root, c)) \(s.label) (\(Theory.spelled(Key(root: c.root, scale: s, flats: flats(c))).joined(separator: " ")))" }.joined(separator: "\n")
        }
        if has("erweiterungen|spannungstöne|optionstöne|tensions?|extensions?") { return title + ": " + tensions(c).joined(separator: " · ") }
        if has("ersatz|ersetzen|statt|anstelle|anstatt|substitutes?|substitutions?|instead|replace|ersatzakkorde?") { return title + "\n" + substitutes(c).joined(separator: "\n") }
        if has("töne|tönen|noten|notes"), !c.kind.isEmpty || has("akkord|chord") { return title + ": " + c.tones.map { name((c.root + $0) % 12, c) }.joined(separator: " ") }
        return nil
    }
}
