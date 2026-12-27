import Foundation

/// Scales, chords and roman numerals. Pitch classes count from C = 0, MIDI note 60 is C3 as Live writes it.
struct Scale: Equatable {
    let id: String, de: String, en: String, steps: [Int], aliases: [String]
    var label: String { L(de, en) }
}

struct Key: Equatable {
    var root: Int, scale: Scale, flats: Bool
    var pcs: [Int] { scale.steps.map { (root + $0) % 12 } }
    var label: String { let n = Theory.note(root, flats: flats); return Language.english ? "\(n) \(scale.en)" : ["major", "minor"].contains(scale.id) ? "\(n)-\(scale.de)" : "\(n) \(scale.de)" }
    /// Minor for the purpose of numerals: a minor third above the root.
    var minor: Bool { scale.steps.contains(3) && !scale.steps.contains(4) }
}

struct Chord: Equatable {
    var root: Int, tones: [Int], kind: String, bass: Int?
    var pcs: [Int] { tones.map { (root + $0) % 12 } }
    var low: Int { bass ?? root }
    var third: Int? { tones.first { $0 == 3 || $0 == 4 }.map { (root + $0) % 12 } }
    var seventh: Int? { tones.first { $0 == 10 || $0 == 11 || ($0 == 9 && kind == "dim7") }.map { (root + $0) % 12 } }
    func label(_ flats: Bool) -> String { Theory.note(root, flats: flats) + kind + (bass.map { "/" + Theory.note($0, flats: flats && !($0 == (root + 4) % 12 && [2, 4, 9, 11].contains(root))) } ?? "") }  // A7/C#, never A7/Db
}

enum Theory {
    /// id | German | English | semitones | more names
    private static let scaleTable = """
    major|Dur|major|0 2 4 5 7 9 11|ionisch,ionian,maj
    minor|Moll|minor|0 2 3 5 7 8 10|natürlich moll,natürliches moll,reines moll,äolisch,aeolisch,aeolian,natural minor,min
    dorian|Dorisch|Dorian|0 2 3 5 7 9 10|
    phrygian|Phrygisch|Phrygian|0 1 3 5 7 8 10|
    lydian|Lydisch|Lydian|0 2 4 6 7 9 11|
    mixolydian|Mixolydisch|Mixolydian|0 2 4 5 7 9 10|
    locrian|Lokrisch|Locrian|0 1 3 5 6 8 10|
    harmonicminor|Harmonisch Moll|harmonic minor|0 2 3 5 7 8 11|harmonisches moll,moll harmonisch
    locrian6|Lokrisch #6|Locrian natural 6|0 1 3 5 6 9 10|
    ionian5|Ionisch #5|Ionian augmented|0 2 4 5 8 9 11|ionisch übermäßig
    dorian4|Dorisch #4|Dorian #4|0 2 3 6 7 9 10|ukrainisch dorisch,ukrainian dorian,rumänisch,romanian,rumänisch moll,romanian minor
    phrygiandominant|Phrygisch Dominant|Phrygian dominant|0 1 4 5 7 8 10|spanisch phrygisch,freygish,hidschas,hijaz,jüdisch,spanish phrygian,phrygisch dur
    lydian2|Lydisch #2|Lydian #2|0 3 4 6 7 9 11|
    superlocriandim|Ultralokrisch|ultralocrian|0 1 3 4 6 8 9|superlokrisch vermindert
    melodicminor|Melodisch Moll|melodic minor|0 2 3 5 7 9 11|melodisches moll,moll melodisch,jazz moll,jazz minor
    dorianb2|Dorisch b2|Dorian b2|0 1 3 5 7 9 10|phrygisch #6,phrygian #6
    lydianaugmented|Lydisch übermäßig|Lydian augmented|0 2 4 6 8 9 11|lydisch #5,lydian #5
    lydiandominant|Lydisch Dominant|Lydian dominant|0 2 4 6 7 9 10|lydisch b7,akustisch,akustische skala,acoustic,acoustic scale,obertonskala,overtone scale,mixolydisch #11
    mixolydianb6|Mixolydisch b6|Mixolydian b6|0 2 4 5 7 8 10|aeolian dominant,melodisch dur,melodic major,hindu
    locrian2|Lokrisch 2|Locrian natural 2|0 2 3 5 6 8 10|halbvermindert
    altered|Alteriert|altered|0 1 3 4 6 8 10|superlokrisch,super locrian,superlocrian,alterierte skala,altered scale
    harmonicmajor|Harmonisch Dur|harmonic major|0 2 4 5 7 8 11|harmonisches dur
    doubleharmonic|Doppelharmonisch Dur|double harmonic major|0 1 4 5 7 8 11|doppelharmonisch,byzantinisch,byzantine,arabisch,arabic,arabian,bhairav,zigeuner dur,double harmonic,orientalisch,oriental
    hungarianminor|Ungarisch Moll|Hungarian minor|0 2 3 6 7 8 11|ungarisches moll,doppelharmonisch moll,double harmonic minor
    hungarianmajor|Ungarisch Dur|Hungarian major|0 3 4 6 7 9 10|ungarisches dur
    neapolitanminor|Neapolitanisch Moll|Neapolitan minor|0 1 3 5 7 8 11|
    neapolitanmajor|Neapolitanisch Dur|Neapolitan major|0 1 3 5 7 9 11|
    persian|Persisch|Persian|0 1 4 5 6 8 11|
    enigmatic|Enigmatisch|enigmatic|0 1 4 6 8 10 11|
    todi|Todi|Todi|0 1 3 6 7 8 11|
    purvi|Purvi|Purvi|0 1 4 6 7 8 11|
    marwa|Marwa|Marwa|0 1 4 6 7 9 11|
    spanish8|Spanisch achttönig|Spanish eight-tone|0 1 3 4 5 6 8 10|spanisch,spanish
    flamenco|Flamenco|flamenco|0 1 3 4 5 7 8 10|flamenco skala
    majorpentatonic|Dur-Pentatonik|major pentatonic|0 2 4 7 9|pentatonik dur,dur pentatonik,pentatonisch dur,pentatonik,pentatonic,pentatonisch,chinesisch,chinese,yo
    minorpentatonic|Moll-Pentatonik|minor pentatonic|0 3 5 7 10|pentatonik moll,moll pentatonik,pentatonisch moll
    egyptian|Ägyptisch|Egyptian|0 2 5 7 10|suspended pentatonic
    ritusen|Ritusen|Ritusen|0 2 5 7 9|
    manguang|Man Gong|Man Gong|0 3 5 8 10|blues minor pentatonic
    hirajoshi|Hirajoshi|Hirajoshi|0 2 3 7 8|japanisch,japanese
    insen|In-Sen|In-Sen|0 1 5 7 10|insen,in sen
    iwato|Iwato|Iwato|0 1 5 6 10|
    kumoi|Kumoi|Kumoi|0 2 3 7 9|
    inscale|Miyako-Bushi|Miyako-Bushi|0 1 5 7 8|miyako bushi,sakura
    ryukyu|Ryukyu|Ryukyu|0 4 5 7 11|okinawa
    pelog|Pelog (angenähert)|Pelog (approximate)|0 1 3 7 8|balinesisch,balinese
    minorblues|Moll-Blues|minor blues|0 3 5 6 7 10|blues moll,moll blues,bluestonleiter,blues tonleiter,blues skala,blues scale
    majorblues|Dur-Blues|major blues|0 2 3 4 7 9|blues dur,dur blues
    bebopdominant|Bebop Dominant|bebop dominant|0 2 4 5 7 9 10 11|bebop skala,bebop scale
    bebopmajor|Bebop Dur|bebop major|0 2 4 5 7 8 9 11|
    bebopdorian|Bebop Dorisch|bebop Dorian|0 2 3 4 5 7 9 10|
    bebopminor|Bebop Moll|bebop minor|0 2 3 5 7 8 10 11|
    wholetone|Ganzton|whole tone|0 2 4 6 8 10|ganztonleiter,ganztonskala,whole tone scale
    halfwhole|Halbton-Ganzton|half-whole diminished|0 1 3 4 6 7 9 10|halbton ganzton,half whole diminished,half whole,oktatonisch,octatonic
    wholehalf|Ganzton-Halbton|whole-half diminished|0 2 3 5 6 8 9 11|ganzton halbton,whole half diminished,whole half,vermindert,verminderte skala,diminished
    augmentedscale|Übermäßig|augmented|0 3 4 7 8 11|übermäßige skala,augmented scale
    prometheus|Prometheus|Prometheus|0 2 4 6 9 10|skrjabin,scriabin
    tritone|Tritonus-Skala|tritone scale|0 1 4 6 7 10|tritonus skala
    messiaen3|Messiaen 3|Messiaen mode 3|0 2 3 4 6 7 8 10 11|messiaen 3
    messiaen4|Messiaen 4|Messiaen mode 4|0 1 2 5 6 7 8 11|messiaen 4
    messiaen5|Messiaen 5|Messiaen mode 5|0 1 5 6 7 11|messiaen 5
    messiaen6|Messiaen 6|Messiaen mode 6|0 2 4 5 6 8 10 11|messiaen 6
    messiaen7|Messiaen 7|Messiaen mode 7|0 1 2 3 5 6 7 8 9 11|messiaen 7
    mixopenta|Mixolydische Pentatonik|Mixolydian pentatonic|0 4 5 7 10|
    neapolpenta|Neapolitanische Dur-Pentatonik|Neapolitan major pentatonic|0 4 5 6 10|
    vietnam|Vietnamesisch|Vietnamese|0 3 5 7 8|vietnamese 1
    lydianpenta|Lydische Pentatonik|Lydian pentatonic|0 4 6 7 11|
    locrianpenta|Lokrische Pentatonik|Locrian pentatonic|0 3 5 6 10|minor seven flat five pentatonic
    minor6penta|Moll-6-Pentatonik|minor six pentatonic|0 3 5 7 9|
    flat6penta|b6-Pentatonik|flat six pentatonic|0 2 4 7 8|
    scriabinpenta|Skrjabin-Pentatonik|Scriabin pentatonic|0 1 4 7 9|
    wholepenta|Ganzton-Pentatonik|whole tone pentatonic|0 4 6 8 10|
    lydian5penta|Lydische #5-Pentatonik|Lydian #5 pentatonic|0 4 6 8 11|
    lydiandompenta|Lydisch-Dominant-Pentatonik|Lydian dominant pentatonic|0 4 6 7 10|
    minormajpenta|Moll-Dur-Pentatonik|minor major seven pentatonic|0 3 5 7 11|
    alteredpenta|Alterierte Pentatonik|super Locrian pentatonic|0 3 4 6 10|
    minorhexatonic|Moll-Hexatonik|minor hexatonic|0 2 3 5 7 11|
    piongio|Piongio|Piongio|0 2 5 7 9 10|
    prometheusneap|Prometheus Neapolitanisch|Prometheus Neapolitan|0 1 4 6 9 10|
    mystery|Mystery|Mystery|0 1 4 6 8 10|mystery 1
    sixtone|Sechston symmetrisch|six tone symmetric|0 1 4 5 8 9|
    locrianmajor|Lokrisch Dur|Locrian major|0 2 4 5 6 8 10|major locrian
    augheptatonic|Übermäßig siebentönig|augmented heptatonic|0 3 4 5 7 8 11|
    lydiandiminished|Lydisch vermindert|Lydian diminished|0 2 3 6 7 9 11|lydisch b3,lydian b3
    leadingwhole|Ganzton mit Leitton|leading whole tone|0 2 4 6 8 10 11|
    lydianminor|Lydisch Moll|Lydian minor|0 2 4 6 7 8 10|
    orientalscale|Orientalische Leiter|Oriental scale|0 1 4 5 6 9 10|
    flamenco7|Flamenco siebentönig|Flamenco heptatonic|0 1 3 4 6 7 10|
    dorianb5|Dorisch b5|Dorian b5|0 2 3 5 6 9 10|
    phrygianb4|Phrygisch b4|Phrygian b4|0 1 3 4 7 8 10|
    mixolydianb2|Mixolydisch b2|Mixolydian b2|0 1 4 5 7 9 10|mixolydisch b9,mixolydian b9
    lydianaug2|Lydisch #2 #5|Lydian augmented #2|0 3 4 6 8 9 11|lydian #2 #5
    locrianbb7|Lokrisch bb7|Locrian bb7|0 1 3 5 6 8 9|
    lydianaugdom|Lydisch #5 b7|Lydian augmented dominant|0 2 4 6 8 9 10|lydian #5 b7
    locrian2b4|Lokrisch #2 b4|Locrian #2 b4|0 2 3 4 6 8 10|semilocrian b4
    alteredbb3|Alteriert bb3|altered bb3|0 1 2 4 6 8 10|superlocrian bb3
    lydian6|Lydisch #6|Lydian #6|0 2 4 6 7 10 11|
    mixolydian5|Mixolydisch #5|Mixolydian #5|0 2 4 5 8 9 10|mixolydian augmented
    aeolian4|Äolisch #4|Aeolian #4|0 2 3 6 7 8 10|
    locriandominant|Lokrisch Dominant|Locrian dominant|0 1 4 5 6 8 10|locrian natural 3
    ionian2|Ionisch #2|Ionian #2|0 3 4 5 7 9 11|major #2
    ultralocrianbb3|Ultralokrisch bb3|ultralocrian bb3|0 1 2 4 6 8 9|
    lydian26|Lydisch #2 #6|Lydian #2 #6|0 3 4 6 7 10 11|
    ultraphrygian|Ultraphrygisch|ultraphrygian|0 1 3 4 7 8 9|phrygian b4 bb7
    ionian25|Ionisch #2 #5|Ionian augmented #2|0 3 4 5 8 9 11|ionian #2 #5
    locrianbb3|Lokrisch bb3 bb7|Locrian bb3 bb7|0 1 2 5 6 8 9|
    purviraga|Purvi Raga|Purvi raga|0 1 4 5 6 7 8 11|
    beboplocrian|Bebop Lokrisch|bebop Locrian|0 1 3 5 6 7 8 10|
    ichikosucho|Ichikosucho|Ichikosucho|0 2 4 5 6 7 9 11|
    minor6dim|Moll-6 vermindert|minor six diminished|0 2 3 5 7 8 9 11|
    kafi|Kafi Raga|Kafi raga|0 3 4 5 7 9 10 11|
    compositeblues|Vollständige Blues-Leiter|composite blues|0 2 3 4 5 6 7 9 10|
    chromatic|Chromatisch|chromatic|0 1 2 3 4 5 6 7 8 9 10 11|chromatik,chromatische skala
    """
    static let scales: [Scale] = scaleTable.split(separator: "\n").map { row in
        let c = row.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        let own = [c[1], c[2]].map { $0.lowercased().replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: #" \(.*\)"#, with: "", options: .regularExpression) }
        return Scale(id: c[0], de: c[1], en: c[2], steps: c[3].split(separator: " ").map { Int($0)! }, aliases: Array(Set(own + c[4].split(separator: ",").map(String.init))))
    }
    static func scale(_ id: String) -> Scale { scales.first { $0.id == id }! }

    static func tones(_ kind: String) -> [Int]? { kinds.first { $0.0 == kind }?.1 }

    static func note(_ pc: Int, flats: Bool) -> String {
        (flats ? ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"] : ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"])[(pc % 12 + 12) % 12]
    }
    /// 60 -> "C3"
    static func midi(_ p: Int) -> String { note(p, flats: false) + "\(p / 12 - 2)" }

    /// The usual signature decides between sharps and flats.
    static func flats(_ root: Int, _ scale: Scale) -> Bool {
        let minor = scale.steps.contains(3) && !scale.steps.contains(4)
        return minor ? [0, 2, 3, 5, 7, 10].contains(root) : [1, 3, 5, 8, 10].contains(root)
    }

    /// Seven-note scales use every letter once: F# major has an E#, not an F.
    static func spelled(_ key: Key) -> [String] {
        let letters = ["C", "D", "E", "F", "G", "A", "B"], natural = [0, 2, 4, 5, 7, 9, 11], first = note(key.root, flats: key.flats)
        guard key.scale.steps.count == 7, let start = letters.firstIndex(of: String(first.prefix(1))) else { return key.pcs.map { note($0, flats: key.flats) } }
        return key.pcs.enumerated().map { i, pc in
            let k = (start + i) % 7
            var d = (pc - natural[k]) % 12
            if d > 6 { d -= 12 }; if d < -6 { d += 12 }
            return abs(d) > 2 ? note(pc, flats: key.flats) : letters[k] + String(repeating: d > 0 ? "#" : "b", count: abs(d))
        }
    }

    /// German and English note names. A German "B" is a B flat, but only where the sentence is German ("B-Dur").
    static func root(_ word: String, german: Bool) -> (Int, Bool)? {
        let w = word.lowercased().replacingOccurrences(of: "♯", with: "#").replacingOccurrences(of: "♭", with: "b")
        if german, w == "b" { return (10, true) }
        let table: [String: Int] = ["c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "h": 11, "b": 11, "cis": 1, "dis": 3, "eis": 5, "fis": 6, "gis": 8, "ais": 10, "his": 0, "ces": 11, "des": 1, "es": 3, "fes": 4, "ges": 6, "as": 8, "hes": 10,
                                    "c#": 1, "d#": 3, "e#": 5, "f#": 6, "g#": 8, "a#": 10, "b#": 0, "h#": 0, "cb": 11, "db": 1, "eb": 3, "fb": 4, "gb": 6, "ab": 8, "bb": 10, "hb": 10]
        guard let pc = table[w] else {
            let parts = w.split(separator: " ").map(String.init)
            guard parts.count == 2, let base = table[parts[0]], parts[0].count == 1 else { return nil }
            return parts[1] == "sharp" ? ((base + 1) % 12, false) : parts[1] == "flat" ? ((base + 11) % 12, true) : nil
        }
        return (pc, ["ces", "des", "es", "fes", "ges", "as", "hes", "cb", "db", "eb", "fb", "gb", "ab", "bb", "hb"].contains(w))
    }

    /// "F#m7/C#"
    static func chord(_ text: String) -> Chord? {
        guard let g = Parser.match(#"([A-H])([#b♯♭]?)([^/]*(?:/9(?:#11)?)?)(?:/([A-H][#b♯♭]?))?"#, text), let (r, _) = root(g[0] + g[1], german: false) else { return nil }
        guard let kind = kind(g[2]), let t = tones(kind) else { return nil }
        return Chord(root: r, tones: t, kind: kind, bass: g[3].isEmpty ? nil : root(g[3], german: false)?.0)
    }

    /// Also inversions ("V^3": third in the bass), pedal points ("IV@1") and the augmented sixths It6, Ger6, Fr6.
    /// "bVII", "ii7", "V7/ii", "viiø". In minor VI is the sixth step of natural minor, as players say it.
    static func numeral(_ text: String, in key: Key) -> Chord? {
        if let at = text.firstIndex(where: { "^@".contains($0) }), let n = Int(text[text.index(after: at)...]) {
            guard var c = numeral(String(text[..<at]), in: key) else { return nil }
            if text[at] == "@" { c.bass = (key.root + (n == 5 ? 7 : 0)) % 12 } else {
                let want = [3: [3, 4, 2, 5], 5: [7, 6, 8], 7: [10, 11, 9]][n] ?? []
                guard let t = c.tones.first(where: { want.contains($0) }) else { return nil }
                c.bass = (c.root + t) % 12
            }
            if c.bass == c.root { c.bass = nil }
            return c
        }
        if let kind = ["It6": "7", "Ger6": "7", "Fr6": "7b5"][text] { return Chord(root: (key.root + 8) % 12, tones: tones(kind)!, kind: kind, bass: nil) }
        guard let g = Parser.match(#"([b#]?)(VII|VI|V|IV|III|II|I|vii|vi|v|iv|iii|ii|i)([^/]*)(?:/([b#]?(?:VII|VI|V|IV|III|II|I|vii|vi|v|iv|iii|ii|i)))?"#, text) else { return nil }
        let order = ["i", "ii", "iii", "iv", "v", "vi", "vii"], lower = g[1] == g[1].lowercased(), step = order.firstIndex(of: g[1].lowercased())!
        let major = [0, 2, 4, 5, 7, 9, 11], minor = [0, 2, 3, 5, 7, 8, 10]
        var home = key.root, table = key.minor ? minor : major
        if !g[3].isEmpty { guard let t = numeral(g[3], in: key) else { return nil }; home = t.root; table = major }
        var semis = g[0].isEmpty ? table[step] : major[step] + (g[0] == "b" ? -1 : 1)
        if g[0].isEmpty, step == 6, lower, g[2].hasPrefix("°") { semis = 11 }  // the leading-tone chord
        let kind: String
        switch g[2] {
        case "": kind = lower ? "m" : ""
        case "°": kind = "dim"
        case "°7": kind = "dim7"
        case "ø": kind = "m7b5"
        case "+": kind = "aug"
        case "+7": kind = "aug7"
        case "69": kind = "6/9"
        case "7", "9", "6", "11", "13": kind = (lower ? "m" : "") + g[2]
        case "add9": kind = lower ? "madd9" : "add9"
        case "maj7": kind = lower ? "mmaj7" : "maj7"
        case "sus4", "sus2", "7sus4", "9sus4", "5", "7b9", "7#9", "7#11": kind = g[2]
        default:
            guard let k = (lower ? Theory.kind("m" + g[2]) : nil) ?? Theory.kind(g[2]) else { return nil }
            kind = k
        }
        return tones(kind).map { Chord(root: (home + semis + 12) % 12, tones: $0, kind: kind, bass: nil) }
    }

    /// Thirds stacked inside any scale; scales with fewer or more notes give the chords that lie in them.
    static func stacked(_ key: Key, _ degree: Int, size: Int = 3) -> Chord {
        let n = key.scale.steps.count, at = { (i: Int) in key.scale.steps[i % n] + 12 * (i / n) }
        let d = (degree % n + n) % n, wide = n > 8 ? 4 : n == 8 ? 3 : 2
        let tones = (0..<size).map { at(d + $0 * (n < 7 && n > 5 && $0 > 0 ? 2 : wide)) - at(d) }
        let kind = kinds.first { $0.1 == tones }?.0
        return Chord(root: (key.root + at(d)) % 12, tones: tones, kind: kind ?? "(" + tones.dropFirst().map { note(key.root + at(d) + $0, flats: key.flats) }.joined(separator: " ") + ")", bass: nil)
    }

    /// The scale that fits one chord: a borrowed tone replaces its neighbour, so the melody never rubs against it.
    static func local(_ key: Key, _ chord: Chord) -> Set<Int> {
        var out = Set(key.pcs)
        for c in chord.pcs where !out.contains(c) {
            for n in [(c + 1) % 12, (c + 11) % 12] where !chord.pcs.contains(n) { out.remove(n) }
            out.insert(c)
        }
        return out
    }
}

/// Same request and same number give the same music; "another version" counts up.
struct Dice: RandomNumberGenerator {
    var s: UInt64
    init(_ text: String, _ n: Int) { s = text.utf8.reduce(14695981039346656037) { ($0 ^ UInt64($1)) &* 1099511628211 } &+ UInt64(n) &* 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        s &+= 0x9E3779B97F4A7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func pick<T>(_ a: [T]) -> T { a[Int.random(in: 0..<a.count, using: &self)] }
    mutating func chance(_ p: Double) -> Bool { Double.random(in: 0..<1, using: &self) < p }
}
